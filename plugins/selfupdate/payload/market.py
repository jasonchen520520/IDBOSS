# -*- coding: utf-8 -*-
# ==========================================================
# IDBoss 市场模块 v4（挂进 store.py）
# 职责：
#   1. 拉取仓库 index.json（长连接复用 + 版本标签/sha 多线兜底）
#   2. 下载插件包、sha256 校验、交给 store.install_pkg 安装
#   3. 安装成功上报 device_id+plugin_id，后端按设备去重计 install_count
#   4. 合并远程清单：未安装的进「仓库」页，已装的做版本比对
# v4 关键改动（2026-12-31）：
#   车机到 CDN 的 TLS 握手耗时忽高忽低（实测 0.4 秒 ~ 32 秒），旧代码每请求新建连接，
#   于是「同步」耗时随机飙到 16~40 秒。现改为：连接池复用 + 开机后台预热 + 取清单后台线程
#   带截止时间（有缓存立即返回，绝不把界面卡住），并把 sha 引用缓存落盘，避免每次问 GitHub。
# ==========================================================
import os, json, time, hashlib, threading, http.client, queue

try:
    from urllib.parse import urlsplit, quote
    from urllib.error import HTTPError
except ImportError:  # py2
    from urlparse import urlsplit
    from urllib import quote
    from urllib2 import HTTPError

try:
    import ssl
except ImportError:
    ssl = None

# ---- 配置（写进 /data/idboss/store.conf，可被 store.conf 覆盖）----
# 国内主源：jsDelivr（免费 CDN，直接加速 GitHub 公开仓库；无需账号/域名）
DEFAULT_MARKET_URL = "https://cdn.jsdmirror.com/gh/jasonchen520520/IDBOSS-ID4@main"
# 兜底源：GitHub raw 与 fastly jsDelivr；以后可把其他地址填到 MARKET_FALLBACK_URLS
GITHUB_MARKET_URL = "https://raw.githubusercontent.com/jasonchen520520/IDBOSS-ID4/main"
FASTLY_MARKET_URL = "https://fastly.jsdelivr.net/gh/jasonchen520520/IDBOSS-ID4@main"
CN_MARKET_URL = "https://jsdelivr.pai233.top/gh/jasonchen520520/IDBOSS-ID4@main"
DEFAULT_MARKET_FALLBACKS = [CN_MARKET_URL, "https://cdn.jsdelivr.net/gh/jasonchen520520/IDBOSS-ID4@main", FASTLY_MARKET_URL, GITHUB_MARKET_URL]
# MARKET_URL = "http://<你的小后端>:8080"
# MARKET_FALLBACK_URLS = "https://...,https://..."
# MARKET_TOKEN = "CHANGE_ME_PRIVATE_TOKEN"
# NET_POLICY = "wifi_first"   # wifi_first / wifi_only / cellular


GH_RAW = "raw.githubusercontent.com/"


def url_candidates(url):
    """给一个下载地址，返回多线路候选：国内 jsDelivr 镜像 + jsDelivr 三节点 + gh-proxy/ghproxy + GitHub。"""
    out = [url]
    gh = None
    try:
        us = urlsplit(url)
        host = (us.hostname or "").lower()
        path = us.path or ""
        jsd_hosts = ("cdn.jsdmirror.com", "jsdelivr.pai233.top", "jsd.onmicrosoft.cn",
                     "cdn.jsdelivr.net", "fastly.jsdelivr.net", "gcore.jsdelivr.net")
        if host in jsd_hosts and "/gh/" in path:
            gh = path.split("/gh/", 1)[1]
    except Exception:
        gh = None
    if gh and "@" in gh.split("/", 2)[1]:
        user, rest = gh.split("/", 1)
        repo, rest2 = rest.split("@", 1)
        if "/" in rest2:
            ref, path = rest2.split("/", 1)
            raw = "https://raw.githubusercontent.com/%s/%s/%s/%s" % (user, repo, ref, path)
            return [
                "https://cdn.jsdmirror.com/gh/%s/%s@%s/%s" % (user, repo, ref, path),
                "https://jsdelivr.pai233.top/gh/%s/%s@%s/%s" % (user, repo, ref, path),
                "https://cdn.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, ref, path),
                "https://fastly.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, ref, path),
                "https://gcore.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, ref, path),
                "https://gh-proxy.com/" + raw,
                "https://ghproxy.net/" + raw,
                raw,
            ]
    if GH_RAW in url:
        try:
            user, repo, br, path = url.split(GH_RAW, 1)[1].split("/", 3)
            out = [
                "https://cdn.jsdmirror.com/gh/%s/%s@%s/%s" % (user, repo, br, path),
                "https://jsdelivr.pai233.top/gh/%s/%s@%s/%s" % (user, repo, br, path),
                "https://gh-proxy.com/" + url,
                "https://ghproxy.net/" + url,
                "https://cdn.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, br, path),
                "https://fastly.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, br, path),
                "https://gcore.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, br, path),
                url,
            ]
        except Exception:
            out = ["https://gh-proxy.com/" + url, "https://ghproxy.net/" + url, url]
    return out


SOURCE_PRESETS = [
    ("cn", "国内镜像①（最快·默认）", "https://cdn.jsdmirror.com/gh/jasonchen520520/IDBOSS-ID4@main"),
    ("jsd", "jsDelivr 镜像②（海外）", "https://cdn.jsdelivr.net/gh/jasonchen520520/IDBOSS-ID4@main"),
    ("github", "GitHub 官方③（较慢）", "https://raw.githubusercontent.com/jasonchen520520/IDBOSS-ID4/main"),
]


def source_key(store):
    k = _conf(store, "MARKET_SOURCE", "cn")
    for key, _, _ in SOURCE_PRESETS:
        if key == k:
            return key
    return "cn"


def source_url(store):
    k = source_key(store)
    for key, _, url in SOURCE_PRESETS:
        if key == k:
            return url
    return SOURCE_PRESETS[0][2]


def source_list():
    return [{"key": k, "name": n, "url": u} for k, n, u in SOURCE_PRESETS]


def _gh_parts(url):
    try:
        us = urlsplit(url)
        host = (us.hostname or "").lower()
        path = us.path or ""
        if GH_RAW in url:
            user, repo, br, rest = url.split(GH_RAW, 1)[1].split("/", 3)
            return user, repo, br, rest
        if host in ("cdn.jsdmirror.com", "jsdelivr.pai233.top", "jsd.onmicrosoft.cn",
                    "cdn.jsdelivr.net", "fastly.jsdelivr.net", "gcore.jsdelivr.net") and "/gh/" in path:
            gh = path.split("/gh/", 1)[1]
            user, rest = gh.split("/", 1)
            repo, rest2 = rest.split("@", 1)
            ref, rest3 = rest2.split("/", 1)
            return user, repo, ref, rest3
    except Exception:
        pass
    return None


def source_candidates(store, url):
    """按用户选择的下载源只展开该源自己的线路，不偷偷换到别家。"""
    k = source_key(store)
    parts = _gh_parts(url)
    if not parts:
        return [url]
    user, repo, ref, path = parts
    raw = "https://raw.githubusercontent.com/%s/%s/%s/%s" % (user, repo, ref, path)
    if k == "github":
        return [raw]
    if k == "jsd":
        return [
            "https://cdn.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, ref, path),
            "https://fastly.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, ref, path),
            "https://gcore.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, ref, path),
        ]
    # 国内镜像：两个国内节点互为备用
    return [
        "https://cdn.jsdmirror.com/gh/%s/%s@%s/%s" % (user, repo, ref, path),
        "https://jsdelivr.pai233.top/gh/%s/%s@%s/%s" % (user, repo, ref, path),
    ]


def _probe_fastest(store, urls, timeout=4.0):
    """并发探测各线路首包，按响应快慢排序；只读响应头就断开，不拉整包。"""
    if len(urls) <= 1:
        return list(urls)
    q = queue.Queue()
    def worker(u):
        t0 = time.time()
        try:
            us = urlsplit(u)
            scheme = us.scheme or "https"
            host = us.hostname or ""
            port = us.port
            path = us.path or "/"
            if us.query:
                path += "?" + us.query
            try:
                path = quote(path, safe="/%:@!$&'()*+,;=-._~?")
            except Exception:
                pass
            c = _open(scheme, host, port, timeout)
            try:
                c.request("GET", path, headers={"User-Agent": "IDBOSS/" + str(getattr(store, "VERSION", "2.3.4")), "Range": "bytes=0-0"})
                r = c.getresponse()
                ok = r.status in (200, 206)
                try:
                    r.read(64)
                except Exception:
                    pass
                r.close()
                q.put((time.time() - t0 if ok else 1e9, u))
            finally:
                try:
                    c.close()
                except Exception:
                    pass
        except Exception:
            q.put((1e9, u))
    for u in urls:
        t = threading.Thread(target=worker, args=(u,))
        t.daemon = True
        t.start()
    res = []
    first_at = 0
    end = time.time() + timeout + 0.5
    while len(res) < len(urls):
        now = time.time()
        rem = end - now
        if rem <= 0:
            break
        if first_at and now - first_at >= 0.35:
            break
        try:
            res.append(q.get(timeout=min(0.2, rem)))
            if not first_at:
                first_at = time.time()
        except queue.Empty:
            continue
    res.sort()
    seen = set()
    out = []
    for _, u in res:
        if u not in seen:
            seen.add(u)
            out.append(u)
    for u in urls:
        if u not in seen:
            out.append(u)
    return out


def _conf(store, key, default=""):
    return store.conf_get(key, default)


def market_urls(store):
    """当前选择的下载源；选哪个就只走哪个源，不自动混其它平台。"""
    out = [source_url(store)]
    extra = _conf(store, "MARKET_FALLBACK_URLS", "")
    if extra and source_key(store) == "custom":
        for b in extra.split(","):
            b = b.strip().rstrip("/")
            if b and b not in out:
                out.append(b)
    return out


def market_url(store):
    return source_url(store)


def market_token(store):
    return _conf(store, "MARKET_TOKEN", "")


# ---------------- 连接池：同一台主机只握手一次，之后复用 ----------------
_POOL = {}
_POOL_LOCK = threading.RLock()
_CTX = None


def _ctx():
    global _CTX
    if _CTX is None:
        try:
            _CTX = ssl.create_default_context() if ssl else False
        except Exception:
            _CTX = False
    return _CTX or None


def _drop(key):
    c = _POOL.pop(key, None)
    if c is not None:
        try:
            c.close()
        except Exception:
            pass


def _open(scheme, host, port, timeout):
    if scheme == "https":
        c = http.client.HTTPSConnection(host, port or 443, timeout=timeout, context=_ctx())
    else:
        c = http.client.HTTPConnection(host, port or 80, timeout=timeout)
    c.connect()
    return c


def http_get(store, url, timeout=8, _hops=0, _with_token=True, retries=1):
    """带 token 的 GET，复用长连接；默认失败重连一次。
    retries=0 时给“同步目录”快速失败用：每个源最多等 timeout 秒，绝不被一个死源拖几十秒。
    支持跟进 301/302/303/307/308（CDN/镜像会 302 跳转）。"""
    token = market_token(store)
    headers = {"User-Agent": "IDBOSS/" + str(getattr(store, "VERSION", "2.2.0"))}
    if token and _with_token:
        headers["X-Token"] = token
        if "token=" not in url:
            url += ("&token=" if "?" in url else "?token=") + token
    u = urlsplit(url)
    scheme = u.scheme or "https"
    host = u.hostname or ""
    port = u.port
    path = u.path or "/"
    if u.query:
        path += "?" + u.query
    try:
        path = quote(path, safe="/%:@!$&'()*+,;=-._~?")
    except Exception:
        pass
    key = (scheme, host, port)
    last = None
    for attempt in range(retries + 1):
        with _POOL_LOCK:
            try:
                c = _POOL.get(key)
                if c is None:
                    # 连接/握手超时直接按 timeout 算，失败就让上层换源，不在这里死等
                    c = _open(scheme, host, port, timeout)
                    _POOL[key] = c
                if c.sock is not None:
                    try:
                        c.sock.settimeout(timeout)
                    except Exception:
                        pass
                c.request("GET", path, headers=headers)
                r = c.getresponse()
                status = r.status
                if status in (301, 302, 303, 307, 308):
                    loc = r.getheader("Location") or ""
                    try:
                        r.read()
                    except Exception:
                        pass
                    _drop(key)
                    if loc and _hops < 5:
                        if loc.startswith("/"):
                            loc = scheme + "://" + host + loc
                        # 跳转后的第三方域名不再带 token，避免泄漏
                        return http_get(store, loc, timeout=timeout, _hops=_hops + 1, _with_token=False, retries=retries)
                    raise HTTPError(url, status, "HTTP %d 跳转失败" % status, r.headers, None)
                body = r.read()
                if (r.getheader("Connection", "") or "").lower() == "close" or status != 200:
                    _drop(key)
                if status != 200:
                    raise HTTPError(url, status, "HTTP %d" % status, r.headers, None)
                return body
            except HTTPError:
                raise
            except Exception as e:
                _drop(key)
                last = e
                if attempt < retries:
                    time.sleep(0.15)
                    continue
                raise
    raise last

def http_get_direct(store, url, timeout=12, _hops=0):
    """不进连接池的直连 GET（用于多线并发抢清单，互不阻塞、不占池锁）。"""
    headers = {"User-Agent": "IDBOSS/" + str(getattr(store, "VERSION", "2.3.3"))}
    u = urlsplit(url)
    scheme = u.scheme or "https"
    host = u.hostname or ""
    port = u.port
    path = u.path or "/"
    if u.query:
        path += "?" + u.query
    try:
        path = quote(path, safe="/%:@!$&'()*+,;=-._~?")
    except Exception:
        pass
    c = _open(scheme, host, port, timeout)
    try:
        c.request("GET", path, headers=headers)
        r = c.getresponse()
        status = r.status
        if status in (301, 302, 303, 307, 308):
            loc = r.getheader("Location") or ""
            try:
                r.read()
            except Exception:
                pass
            if loc and _hops < 5:
                if loc.startswith("/"):
                    loc = scheme + "://" + host + loc
                return http_get_direct(store, loc, timeout=timeout, _hops=_hops + 1)
            raise HTTPError(url, status, "HTTP %d 跳转失败" % status, r.headers, None)
        body = r.read()
        if status != 200:
            raise HTTPError(url, status, "HTTP %d" % status, r.headers, None)
        return body
    finally:
        try:
            c.close()
        except Exception:
            pass


def warm(store):
    """开机后台预热：先把 CDN 与 GitHub 的连接握好，用户点同步时就不用现握手。"""
    def go():
        try:
            base = market_url(store)
            try:
                http_get(store, base + "/index.json", timeout=12)
            except Exception:
                pass
            gh = _parse_gh(base)
            if gh:
                try:
                    http_get(store, "https://api.github.com/repos/%s/%s/commits/main" % (gh[0], gh[1]), timeout=12)
                except Exception:
                    pass
        except Exception:
            pass
    try:
        t = threading.Thread(target=go)
        t.daemon = True
        t.start()
    except Exception:
        pass


# ---- 设备指纹：稳定优先，取不到退化 ----
def device_id(store):
    cand = [
        "/data/lge/ssh/id_ed25519.pub",
        "/data/lge/ssh/id_rsa.pub",
        "/data/lge/ssh/authorized_keys",
    ]
    for f in cand:
        try:
            raw = open(f, "rb").read()
            return "ssh:" + hashlib.sha256(raw).hexdigest()[:16]
        except Exception:
            continue
    base = (store.sysinfo().get("host", "") + "|" + store.sysinfo().get("fw", ""))
    return "dev:" + hashlib.sha256(base.encode("utf-8", "ignore")).hexdigest()[:16]


# ---- 联网策略：是否允许走蜂窝 ----
def allow_cellular(store):
    pol = _conf(store, "NET_POLICY", "wifi_first")
    return pol != "wifi_only"


def _has_wifi():
    try:
        for line in open("/proc/net/route"):
            parts = line.split()
            if len(parts) >= 2 and parts[0].startswith("wlan") and parts[2] == "00000000":
                return True
    except Exception:
        pass
    return False


def listed_only(plugins):
    """只允许已上架插件进入商店：verified=实车验证通过，listed=用户确认上架。"""
    return [p for p in (plugins or []) if isinstance(p, dict) and p.get("status") in ("verified", "listed")]


# ---------------- 版本 / 引用 ----------------
_VER_CACHE = {}


def _num_key(v):
    out = []
    for p in str(v).lstrip("vV").split("."):
        n = ""
        for ch in p:
            if ch.isdigit():
                n += ch
            else:
                break
        out.append(int(n) if n else 0)
    return out


def _ver_names(items):
    out = []
    for t in items:
        t = str(t or "").strip()
        if not t:
            continue
        b = t[1:] if t[:1] in ("v", "V") else t
        ok = True
        for part in b.split("."):
            if not part.isdigit():
                ok = False
                break
        if ok:
            out.append(b)
    return out


def _parse_gh(base):
    """从 https://fastly.jsdelivr.net/gh/user/repo@ref/... 里取出 user/repo/ref。"""
    try:
        tail = base.split("/gh/", 1)[1]
        user, rest = tail.split("/", 1)
        repo, ref = rest.split("@", 1)
        repo = repo.split("/", 1)[0]
        ref = ref.split("/", 1)[0]
        return user, repo, ref
    except Exception:
        return None


def _gh_tag_names(store, user, repo):
    api = "https://api.github.com/repos/%s/%s/tags?per_page=50" % (user, repo)
    blob = http_get(store, api, timeout=4, retries=0)
    d = json.loads(blob.decode("utf-8", "ignore"))
    return _ver_names([x.get("name") for x in d if isinstance(x, dict)])


def _jsd_ver_names(store, user, repo):
    api = "https://data.jsdelivr.com/v1/packages/gh/%s/%s" % (user, repo)
    blob = http_get(store, api, timeout=3, retries=0)
    d = json.loads(blob.decode("utf-8", "ignore"))
    return _ver_names([v.get("version") for v in (d.get("versions") or []) if isinstance(v, dict)])


def _gh_head_sha(store, user, repo):
    """main 最新提交 sha：拿 commit sha 当清单地址，jsDelivr 对 sha 可即时取到最新且不被 12 小时缓存拖住。"""
    api = "https://api.github.com/repos/%s/%s/commits/main" % (user, repo)
    try:
        blob = http_get(store, api, timeout=4, retries=0)
    except Exception:
        return ""
    d = json.loads(blob.decode("utf-8", "ignore"))
    sha = str(d.get("sha") or "")
    return sha if len(sha) >= 40 else ""


def _state_dir(store):
    d = getattr(store, "S", "")
    if d:
        return d
    try:
        d = os.path.join(getattr(store, "D", "/data/idboss"), "state")
        if not os.path.isdir(d):
            os.makedirs(d)
        return d
    except Exception:
        return ""


def _ref_cache_file(store):
    d = _state_dir(store)
    return os.path.join(d, "mkt_ref.json") if d else ""


def _ref_disk_get(store, key):
    p = _ref_cache_file(store)
    if not p:
        return "", 0
    try:
        d = json.load(open(p))
        if isinstance(d, dict) and d.get("key") == key:
            return str(d.get("ref") or ""), float(d.get("ts") or 0)
    except Exception:
        pass
    return "", 0


def _ref_disk_put(store, key, ref):
    p = _ref_cache_file(store)
    if not p or not ref:
        return
    try:
        tmp = p + ".tmp"
        open(tmp, "w").write(json.dumps({"key": key, "ref": ref, "ts": time.time()}))
        os.rename(tmp, p)
    except Exception:
        pass


def repo_latest_ref(store, user, repo, ttl=900, allow_gh=False):
    """清单 ref：优先落盘/内存缓存；没有就只问 jsDelivr 数据接口拿最新版本标签（3 秒超时）。
    allow_gh=False 时绝不问 api.github.com，避免国内网络被 GitHub API 拖死整个同步。"""
    key = "ref:" + user + "/" + repo
    now = time.time()
    c = _VER_CACHE.get(key)
    if c and c[1] and (now - c[0]) < ttl:
        return c[1]
    r, ts = _ref_disk_get(store, user + "/" + repo)
    if r and (now - ts) < ttl:
        _VER_CACHE[key] = (ts, r)
        return r
    ref = ""
    if allow_gh:
        try:
            ref = _gh_head_sha(store, user, repo)
        except Exception:
            ref = ""
    if not ref:
        try:
            ver = repo_latest_version(store, user, repo, ttl=0 if ttl == 0 else 300, allow_gh=allow_gh)
            if ver:
                ref = "v" + ver.lstrip("vV")
        except Exception:
            ref = ""
    if ref:
        _ref_disk_put(store, user + "/" + repo, ref)
    elif r:
        ref = r
    _VER_CACHE[key] = (now, ref)
    return ref


def repo_latest_version(store, user, repo, ttl=300, allow_gh=False):
    """要仓库最新版本号：先问 jsDelivr 数据接口（快），拿不到再（可选）问 GitHub 标签；都失败用上次结果。"""
    key = user + "/" + repo
    now = time.time()
    c = _VER_CACHE.get(key)
    if c and (now - c[0]) < ttl:
        return c[1]
    cands = []
    fns = [_jsd_ver_names] + ([_gh_tag_names] if allow_gh else [])
    for fn in fns:
        try:
            got = fn(store, user, repo)
        except Exception:
            got = []
        if got:
            cands += got
            break
    ver = ""
    if cands:
        cands.sort(key=_num_key)
        ver = cands[-1]
    elif c:
        ver = c[1]
    _VER_CACHE[key] = (now, ver)
    return ver


def _pin_ref(store, url):
    """不再钉旧版本标签：CDN 标签接口有延迟，会把新包地址钉到上一个版本导致 404；直接走 main + 查询串破缓存。"""
    return url
def index_bases(store, base, force=False):
    """清单地址候选：先最新版本标签，再 @main；只问 jsDelivr 数据接口，不阻塞等 GitHub API。"""
    out = [base]
    try:
        gh = _parse_gh(base)
        if gh and gh[2] in ("main", "master"):
            user, repo, ref = gh
            head = base[: -(len(ref))]
            cands = []
            ver = repo_latest_version(store, user, repo, ttl=0 if force else 300, allow_gh=False)
            if ver:
                v = ver.lstrip("vV")
                for x in ("v" + v, v):
                    if (head + x) not in cands:
                        cands.append(head + x)
            r = repo_latest_ref(store, user, repo, ttl=0 if force else 900, allow_gh=False)
            if r and (head + r) not in cands:
                cands.append(head + r)
            if cands:
                out = cands + [base]
    except Exception:
        pass
    return out


# ---------------- 取清单：多线并发 + 内置快照兜底 ----------------
# 本次发布写入清单 meta.updated 的最早可接受时间：防止 CDN @main 旧缓存把目录“同步回旧版”
MIN_INDEX_UPDATED = "2027-01-02T13:39:54+08:00"
_LAST = {"plugins": [], "ts": 0, "updated": ""}
_LAST_LOCK = threading.Lock()
_BG = {"ev": None, "res": None}


def _reset_cache():
    """切换下载源后清掉旧清单缓存，下次同步强制重新拉。"""
    try:
        with _LAST_LOCK:
            _LAST["plugins"] = []
            _LAST["ts"] = 0
            _LAST["updated"] = ""
            _BG["ev"] = None
            _BG["res"] = None
        _VER_CACHE.clear()
    except Exception:
        pass


def last_updated():
    with _LAST_LOCK:
        return str(_LAST.get("updated") or "")


def _load_last(store):
    with _LAST_LOCK:
        if _LAST["plugins"]:
            return
    try:
        p = os.path.join(_state_dir(store), "market_cache.json")
        d = json.load(open(p))
        if isinstance(d, dict) and d.get("plugins"):
            with _LAST_LOCK:
                _LAST["plugins"] = d["plugins"]
                _LAST["ts"] = float(d.get("ts") or 0)
                _LAST["updated"] = str(d.get("updated") or "")
    except Exception:
        pass


def _cached_ref(store, user, repo):
    """只读内存/落盘缓存里的版本标签，不发任何网络请求。"""
    r, _ = _ref_disk_get(store, user + "/" + repo)
    if r:
        return r
    c = _VER_CACHE.get("ref:" + user + "/" + repo)
    return c[1] if c and c[1] else ""


def _snapshot(store):
    """内置目录快照（随底座更新包一起装），所有网络源都慢/不通时托管底。"""
    for p in (os.path.join(os.path.dirname(os.path.abspath(__file__)), "index_snapshot.json"),
              os.path.join(getattr(store, "D", "/data/idboss"), "index_snapshot.json")):
        try:
            d = json.load(open(p))
            pl = listed_only(d.get("plugins", []))
            if pl:
                return pl, str((d.get("meta") or {}).get("updated", ""))
        except Exception:
            pass
    return [], ""


def _index_candidates(store, base, force=False):
    """列出所有清单候选地址：jsDelivr 三节点 + fastly/gcore + gh-proxy + GitHub raw + 缓存标签。"""
    urls = []
    seen = set()

    def add(u):
        if u and u not in seen:
            seen.add(u)
            urls.append(u)

    for one_base in [base] + [x for x in market_urls(store) if x != base]:
        one_base = one_base.rstrip("/")
        variants = []
        gh = _parse_gh(one_base)
        if gh and gh[2] in ("main", "master"):
            user, repo, ref = gh
            cached = _cached_ref(store, user, repo)
            if cached:
                for x in ("v" + cached.lstrip("vV"), cached):
                    if "/gh/" in one_base:
                        variants.append(one_base.replace("@%s" % ref, "@%s" % x))
                    elif GH_RAW in one_base:
                        variants.append(one_base.replace(GH_RAW + user + "/" + repo + "/" + ref + "/",
                                                       GH_RAW + user + "/" + repo + "/" + x + "/"))
            variants.append(one_base)
        else:
            variants.append(one_base)
        for vb in variants:
            vb = vb.rstrip("/")
            if vb.endswith("/index.json"):
                u = vb
            else:
                u = vb + "/index.json"
            bust = ""
            if "@main" in vb or "/main" in vb:
                bust = ("?t=%d" % int(time.time()))
            elif "@master" in vb or "/master" in vb:
                bust = ("?t=%d" % int(time.time()))
            for cand in source_candidates(store, u):
                add(cand + (bust if "@main" in vb or "/main" in vb or "@master" in vb or "/master" in vb else ""))
    # 清单很小：无论选哪个源，都并一条 GitHub raw main 的新鲜清单，避免国内 CDN 的 @main 缓存旧目录
    add("https://raw.githubusercontent.com/jasonchen520520/IDBOSS-ID4/main/index.json?t=%d" % int(time.time()))
    return urls


def _race_index(store, urls, timeout=15, floor=""):
    """所有镜像并发 GET，谁先回就先收；再等最多 0.9 秒收齐其它线，取 meta.updated 最新的那份。"""
    q = queue.Queue()

    def worker(u):
        try:
            blob = http_get_direct(store, u, timeout=timeout)
            data = json.loads(blob.decode("utf-8", "ignore"))
            pl = listed_only(data.get("plugins", []))
            if pl:
                q.put((str((data.get("meta") or {}).get("updated", "")), pl, u))
        except Exception:
            pass

    for u in urls:
        t = threading.Thread(target=worker, args=(u,))
        t.daemon = True
        t.start()
    best = None
    first_at = 0
    end = time.time() + timeout
    while time.time() < end:
        now = time.time()
        rem = end - now
        if rem <= 0:
            break
        if best is not None and (not floor or best[0] >= floor):
            wait = min(rem, max(0.05, first_at + 0.9 - now))
            if wait <= 0.05:
                break
        else:
            wait = min(0.2, rem)
        try:
            item = q.get(timeout=wait)
            if best is None:
                first_at = time.time()
            if best is None or item[0] > best[0]:
                best = item
        except queue.Empty:
            continue
    return best


def _fetch_now(store, base, force=False):
    """真正去网上取清单（内部用），返回 (plugins, err, updated)。
    多线并发：cdn/fastly/gcore.jsdelivr + gh-proxy + raw.githubusercontent；
    每个连接最多等 15 秒（够慢热点握手），不再串行等 GitHub API/数据接口；
    全部网络都不通时退回随包内置的 index_snapshot.json。"""
    urls = _index_candidates(store, base, force)
    with _LAST_LOCK:
        floor = max(MIN_INDEX_UPDATED, str(_LAST.get("updated") or ""))
    best = _race_index(store, urls, timeout=15, floor=floor)
    snap_pl, snap_upd = _snapshot(store)
    if best:
        upd, pl, used = best
        if snap_pl and snap_upd and snap_upd > upd:
            # 内置快照比 CDN 旧缓存还新，用快照
            try:
                store.log("清单命中旧缓存 %s，改用内置快照 %s" % (upd, snap_upd))
            except Exception:
                pass
            return snap_pl, "", snap_upd
        return pl, "", upd
    if snap_pl:
        try:
            store.log("所有网络源超时，改用内置目录快照 %s" % snap_upd)
        except Exception:
            pass
        return snap_pl, "", snap_upd
    return [], "联网失败（热点/网络都不通）", ""


def _bg_worker(store, ev, res, base, force=False):
    try:
        pl, err, upd = _fetch_now(store, base, force)
        res["pl"], res["err"], res["upd"] = pl, err, upd
        if pl and not err:
            with _LAST_LOCK:
                old = str(_LAST.get("updated") or "")
                if not old or not upd or upd >= old:
                    _LAST["plugins"] = pl
                    _LAST["ts"] = time.time()
                    _LAST["updated"] = upd or old
            try:
                p = os.path.join(_state_dir(store), "market_cache.json")
                tmp = p + ".tmp"
                with _LAST_LOCK:
                    obj = {"ts": _LAST["ts"], "updated": _LAST["updated"], "plugins": _LAST["plugins"]}
                with open(tmp, "w") as f:
                    json.dump(obj, f, ensure_ascii=False)
                os.rename(tmp, p)
            except Exception:
                pass
    except Exception as e:
        res["pl"], res["err"] = [], "拉取市场失败：%s" % e
    finally:
        try:
            ev.set()
        except Exception:
            pass


def fetch_index(store, deadline=3.0, force=False):
    """取远程清单：有缓存就最多等 deadline 秒，超时先返回缓存、后台继续；
    没有缓存（比如刚开机）才多等一会儿。force=True 一定另起新线程拿最新，绝不复用旧请求。"""
    base = market_url(store)
    if not base:
        return [], "未配置 MARKET_URL"
    _load_last(store)
    if force:
        deadline = max(deadline, 10.0)
    with _LAST_LOCK:
        ev = _BG["ev"]
        res = _BG["res"]
        if force or ev is None or ev.is_set():
            res = {}
            ev = threading.Event()
            _BG["ev"], _BG["res"] = ev, res
            t = threading.Thread(target=_bg_worker, args=(store, ev, res, base, force))
            t.daemon = True
            t.start()
        have = bool(_LAST["plugins"])
    if not ev.wait(deadline if have else max(deadline, 12.0)):
        with _LAST_LOCK:
            cache = list(_LAST["plugins"])
        if cache:
            return cache, "后台同步中（网络慢，稍后自动拿到最新）"
        return [], "正在后台多线同步，请稍等几秒"
    with _LAST_LOCK:
        if _BG["ev"] is ev:
            _BG["ev"] = None
            _BG["res"] = None
    pl, err = res.get("pl") or [], res.get("err") or ""
    if not pl:
        with _LAST_LOCK:
            cache = list(_LAST["plugins"])
        return cache, err
    return pl, err


def download_and_install(store, plugin, on_log=None):
    raw = plugin.get("file_url", "")
    if not raw:
        return False, "清单里没有下载地址"
    # 相对地址：按主源、备用源依次展开；绝对地址：只走该地址
    if raw.startswith("http"):
        urls = [raw]
    else:
        rel = raw.lstrip("/")
        urls = [b.rstrip("/") + "/" + rel for b in market_urls(store)]
    if not urls:
        urls = [raw]
    want = (plugin.get("sha256") or "").lower()
    all_cands = []
    for base_url in urls:
        u = _pin_ref(store, base_url)
        bust = ("&" if "?" in u else "?") + "v=" + (want[:8] or str(int(time.time())))
        for cand in source_candidates(store, u):
            cand = cand + bust
            if cand not in all_cands:
                all_cands.append(cand)
    # 先并发探速，再按最快线路依次下；第一条慢/断不会把 60 秒耗死，马上换下一条
    ordered = _probe_fastest(store, all_cands, timeout=4.0)
    blob, last, bad, used_url = None, "", "", ordered[0] if ordered else ""
    for cand in ordered:
        try:
            got = http_get_direct(store, cand, timeout=45)
        except Exception as e:
            last = "%s" % e
            continue
        if want and hashlib.sha256(got).hexdigest() != want:
            bad = "缓存里是旧包"
            continue
        blob = got
        used_url = cand
        break
    if blob is None:
        return False, "下载失败（所有下载源/镜像都不通：%s；%s）" % (last, bad)
    K = os.path.join(store.D, "pkgs")
    store.makedirs(K)
    fn = os.path.basename(used_url.split("?")[0]) or (plugin["id"] + ".tar.gz")
    dst = os.path.join(K, fn)
    with open(dst, "wb") as f:
        f.write(blob)
    msg = store.install_pkg(dst)
    if not msg.startswith("已安装"):
        return False, msg
    report_install(store, plugin["id"])
    return True, msg

def http_post(store, url, payload, timeout=10):
    """带 token 的 JSON POST（上报用，低频，单独开连接不影响取清单的池子）。"""
    token = market_token(store)
    headers = {
        "User-Agent": "IDBOSS/" + str(getattr(store, "VERSION", "2.2.0")),
        "Content-Type": "application/json",
    }
    if token:
        headers["X-Token"] = token
    u = urlsplit(url)
    path = (u.path or "/") + (("?" + u.query) if u.query else "")
    c = _open(u.scheme or "https", u.hostname or "", u.port, max(timeout, 20))
    try:
        c.request("POST", path, body=payload, headers=headers)
        r = c.getresponse()
        return r.read()
    finally:
        try:
            c.close()
        except Exception:
            pass


def report_install(store, plugin_id):
    base = market_url(store)
    token = market_token(store)
    if not base or not token:
        return
    try:
        payload = json.dumps({
            "device_id": device_id(store),
            "plugin_id": plugin_id,
        }).encode("utf-8")
        http_post(store, base + "/api/install", payload, timeout=8)
    except Exception:
        pass


def _ver_gt(a, b):
    """a 是否比 b 新（点分数字逐段比，忽略 v 前缀）。"""
    def key(v):
        out = []
        for seg in str(v or "").lstrip("vV").split("."):
            n = "".join(ch for ch in seg if ch.isdigit())
            out.append(int(n) if n else 0)
        return out
    ka, kb = key(a), key(b)
    n = max(len(ka), len(kb))
    ka += [0] * (n - len(ka))
    kb += [0] * (n - len(kb))
    return ka > kb


def merge_remote(local_plugins, remote_plugins):
    """合并：已装的带上远程计数/最新版本；未装的作为可安装项返回。
    返回 (installed_merged, available)。"""
    local_ids = {p["id"]: p for p in local_plugins}
    available = []
    for rp in remote_plugins:
        if rp.get("status") not in ("verified", "listed"):
            continue
        pid = rp.get("id")
        lp = local_ids.get(pid)
        if lp:
            lp["remote"] = rp
            lp["download_count"] = rp.get("download_count", 0)
            lp["install_count"] = rp.get("install_count", 0)
            lp["function"] = rp.get("function", "")
            lp["guide"] = rp.get("guide", [])
            lp["risk"] = rp.get("risk", "")
            lp["remote_ver"] = rp.get("version", "")
            lp["whats_new"] = rp.get("whats_new", "")
            if lp.get("remote_ver"):
                # 最新版本以远程清单为准，本地 catalog 只做离线兜底；只在远程更新时才提示可更新，绝不提示降级
                lp["newver"] = str(lp["remote_ver"])
                lp["updatable"] = _ver_gt(lp["remote_ver"], lp.get("ver", ""))
        else:
            available.append(rp)
    return local_plugins, available
