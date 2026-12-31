# -*- coding: utf-8 -*-
# ==========================================================
# IDBoss 市场模块 v3（挂进 store.py）
# 职责：
#   1. 带 token 拉取私有仓库 index.json（WiFi 优先，蜂窝兜底）
#   2. 下载插件包、sha256 校验、交给 store.install_pkg 安装
#   3. 安装成功上报 device_id+plugin_id，后端按设备去重计 install_count
#   4. 合并远程清单：未安装的进「仓库」页，已装的做版本比对
# 纯标准库，py2/py3 兼容；不改动现有本地插件逻辑。
# ==========================================================
import os, json, time, hashlib

try:
    from urllib.request import urlopen, Request
    from urllib.error import URLError, HTTPError
except ImportError:  # py2
    from urllib2 import urlopen, Request, URLError, HTTPError

# ---- 配置（写进 /data/idboss/store.conf，可被 store.conf 覆盖）----
# MARKET_URL 默认指向公开 GitHub 仓库，可在 store.conf 覆盖
DEFAULT_MARKET_URL = "https://raw.githubusercontent.com/jasonchen520520/IDBOSS-ID4/main"
# MARKET_URL = "http://<你的小后端>:8080"
# MARKET_TOKEN = "CHANGE_ME_PRIVATE_TOKEN"
# NET_POLICY = "wifi_first"   # wifi_first / wifi_only / cellular


# ---- 国内可访问的镜像：GitHub raw 直连经常被 reset，自动换道 ----
GH_RAW = "raw.githubusercontent.com/"


def url_candidates(url):
    """给一个 GitHub raw 链接，返回按「实测可用」排序的候选地址。

    2026-12-30 实车测过（3001 / euto-v9）：raw.githubusercontent.com 直连不通（超时/000），
    cdn.jsdelivr.net 不通（000），gh-proxy.com 通往但会缓存旧文件（同步拿到的还是上一版），
    fastly.jsdelivr.net 通向且能拿到最新（purge 后立刻生效）。所以 fastly 排第一。
    """
    out = [url]
    if GH_RAW in url:
        out = ["https://gh-proxy.com/" + url, url]
        try:
            user, repo, br, path = url.split(GH_RAW, 1)[1].split("/", 3)
            cand = [
                "https://fastly.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, br, path),
                "https://cdn.jsdelivr.net/gh/%s/%s@%s/%s" % (user, repo, br, path),
            ]
            # fastly 排最前：gh-proxy 有缓存会拿到旧版
            out = cand + out
        except Exception:
            pass
    return out


def _conf(store, key, default=""):
    return store.conf_get(key, default)


def market_url(store):
    return _conf(store, "MARKET_URL", DEFAULT_MARKET_URL).rstrip("/")


def market_token(store):
    return _conf(store, "MARKET_TOKEN", "")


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
    # 退化：主机名 + 固件版本哈希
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


def http_get(store, url, timeout=8):
    token = market_token(store)
    headers = {"X-Token": token} if token else {}
    if token and "?" not in url:
        url += "?token=" + token
    elif token:
        url += "&token=" + token
    req = Request(url, headers=headers)
    return urlopen(req, timeout=timeout).read()


def listed_only(plugins):
    """只允许已上架插件进入商店：verified=实车验证通过，listed=用户确认上架。"""
    return [p for p in (plugins or []) if isinstance(p, dict) and p.get("status") in ("verified", "listed")]


# ---- 版本标签优先：jsDelivr 对 @main 有约 12 小时缓存，直接拉 @main 会拿到旧清单 ----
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
    """只留 1.2 / 1.4.1 这种版本样式的标签，去掉前面的 v。"""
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


def _gh_tag_names(store, user, repo):
    """GitHub 标签接口：车机实测 0.7 秒且没有 CDN 缓存延迟，作为主路。"""
    api = "https://api.github.com/repos/%s/%s/tags?per_page=50" % (user, repo)
    req = Request(api, headers={"User-Agent": "Mozilla/5.0", "Accept": "application/vnd.github+json"})
    blob = urlopen(req, timeout=12).read()
    d = json.loads(blob.decode("utf-8", "ignore"))
    return _ver_names([x.get("name") for x in d if isinstance(x, dict)])


def _jsd_ver_names(store, user, repo):
    """jsDelivr 数据接口：可能滞后十几分钟，作为第二路。"""
    api = "https://data.jsdelivr.com/v1/packages/gh/%s/%s" % (user, repo)
    req = Request(api, headers={"User-Agent": "Mozilla/5.0"})
    blob = urlopen(req, timeout=4).read()
    d = json.loads(blob.decode("utf-8", "ignore"))
    return _ver_names([v.get("version") for v in (d.get("versions") or []) if isinstance(v, dict)])


def _gh_head_sha(store, user, repo):
    """main 最新提交 sha：拿 commit sha 当清单地址，jsDelivr 对 sha 可即时取到最新且不会被 12 小时缓存拖住。"""
    api = "https://api.github.com/repos/%s/%s/commits/main" % (user, repo)
    req = Request(api, headers={"User-Agent": "Mozilla/5.0", "Accept": "application/vnd.github+json"})
    blob = urlopen(req, timeout=10).read()
    d = json.loads(blob.decode("utf-8", "ignore"))
    sha = str(d.get("sha") or "")
    return sha if len(sha) >= 40 else ""


def repo_latest_ref(store, user, repo, ttl=120):
    """清单 ref：优先 main 最新 commit sha，拿不到退回最大版本标签。"""
    key = "ref:" + user + "/" + repo
    now = time.time()
    c = _VER_CACHE.get(key)
    if c and (now - c[0]) < ttl:
        return c[1]
    ref = ""
    try:
        ref = _gh_head_sha(store, user, repo)
    except Exception:
        ref = ""
    if not ref:
        try:
            ver = repo_latest_version(store, user, repo)
            if ver:
                ref = "v" + ver.lstrip("vV")
        except Exception:
            ref = ""
    _VER_CACHE[key] = (now, ref)
    return ref


def repo_latest_version(store, user, repo, ttl=120):
    """要仓库最新版本号：GitHub 标签 + jsDelivr 数据接口两路取较新者；两路都失败就用上次结果。"""
    key = user + "/" + repo
    now = time.time()
    c = _VER_CACHE.get(key)
    if c and (now - c[0]) < ttl:
        return c[1]
    cands = []
    for fn in (_gh_tag_names, _jsd_ver_names):
        try:
            got = fn(store, user, repo)
        except Exception:
            got = []
        if got:
            cands += got
            if fn is _gh_tag_names:
                break

    ver = ""
    if cands:
        cands.sort(key=_num_key)
        ver = cands[-1]
    elif c:
        ver = c[1]
    _VER_CACHE[key] = (now, ver)
    return ver


def index_bases(store, base):
    """清单地址候选：main 最新 commit sha 优先，最大版本标签次之，@main 兜底。"""
    out = [base]
    try:
        tail = base.split("/gh/", 1)[1]
        user, rest = tail.split("/", 1)
        repo, ref = rest.split("@", 1)
        repo = repo.split("/", 1)[0]
        if ref in ("main", "master"):
            head = base[:-(len(ref))]
            cands = []
            r = repo_latest_ref(store, user, repo)
            if r:
                cands.append(head + r)
            ver = repo_latest_version(store, user, repo)
            if ver:
                v = ver.lstrip("vV")
                for x in ("v" + v, v):
                    if (head + x) not in cands:
                        cands.append(head + x)
            if cands:
                out = cands + [base]
    except Exception:
        pass
    return out


def fetch_index(store):
    """拉取远程清单，返回 (plugins列表, 错误信息)。
    先按最新版本标签取（绕开 jsDelivr @main 约 12 小时缓存），标签不通再回 @main；
    同一份清单多线（gh-proxy / 直连 / jsDelivr）都拉到就取 meta.updated 最新那份。"""
    base = market_url(store)
    if not base:
        return [], "未配置 MARKET_URL"
    bust = "?t=%d" % int(time.time())
    last = ""
    for b in index_bases(store, base):
        url = b + "/index.json"
        got = []
        for cand in url_candidates(url):
            for attempt in (1, 2):
                try:
                    blob = http_get(store, cand + bust, timeout=10)
                    data = json.loads(blob.decode("utf-8", "ignore"))
                    pl = listed_only(data.get("plugins", []))
                    if pl:
                        upd = str((data.get("meta") or {}).get("updated", ""))
                        got.append((upd, pl, cand))
                        break
                    last = "清单是空的"
                    break
                except HTTPError as e:
                    if e.code == 404:
                        last = "版本标签还没在 CDN 生成（404 %s）" % cand.split("/")[2]
                        break
                    last = "联网失败：HTTP %s" % e.code
                    if attempt == 1 and allow_cellular(store) and _has_wifi():
                        continue
                    break
                except URLError as e:
                    last = "联网失败：%s" % e
                    if attempt == 1 and allow_cellular(store) and _has_wifi():
                        continue
                    break
                except Exception as e:
                    last = "解析清单失败：%s" % e
                    break
        if got:
            if len(got) > 1:
                got.sort(key=lambda x: x[0])
                store.log("清单多线比对：%d 条线，取 updated=%s" % (len(got), got[-1][0] or "无"))
            upd, pl, cand = got[-1]
            if b != base:
                store.log("清单走版本标签：%s" % b.split("/gh/")[-1])
            if cand != url:
                try:
                    store.log("清单改走镜像：%s" % cand.split("/")[2])
                except Exception:
                    pass
            return pl, ""
    return [], last or "联网失败（检查热点/MARKET_URL/token）"


def download_and_install(store, plugin, on_log=None):
    """下载包 → sha256 校验 → 安装 → 上报。返回 (ok, msg)。"""
    url = plugin.get("file_url", "")
    if not url:
        return False, "清单里没有下载地址"
    if not url.startswith("http"):
        url = market_url(store).rstrip("/") + "/" + url.lstrip("/")
    # 带上 token
    token = market_token(store)
    if token and "?" not in url:
        url += "?token=" + token
    elif token:
        url += "&token=" + token
    want = (plugin.get("sha256") or "").lower()
    blob, last, bad = None, "", ""
    # 代理会缓存旧包：带 sha 前 8 位当版本号绕缓存，并且校验不过就换下一条线
    bust = ("&" if "?" in url else "?") + "v=" + (want[:8] or str(int(time.time())))
    for cand in url_candidates(url):
        try:
            got = http_get(store, cand + bust, timeout=60)
        except Exception as e:
            last = "%s" % e
            continue
        if want:
            if hashlib.sha256(got).hexdigest() != want:
                bad = "缓存里是旧包"
                continue
        blob = got
        break
    if blob is None:
        return False, "下载失败（代理/镜像都不通：%s；%s）" % (last, bad)
    # 落盘交给 store.install_pkg
    K = os.path.join(store.D, "pkgs")
    store.makedirs(K)
    fn = os.path.basename(url.split("?")[0]) or (plugin["id"] + ".tar.gz")
    dst = os.path.join(K, fn)
    with open(dst, "wb") as f:
        f.write(blob)
    msg = store.install_pkg(dst)
    if not msg.startswith("已安装"):
        return False, msg
    report_install(store, plugin["id"])
    return True, msg


def report_install(store, plugin_id):
    """安装成功上报，后端去重计 install_count；失败静默，不影响安装。"""
    base = market_url(store)
    token = market_token(store)
    if not base or not token:
        return
    try:
        payload = json.dumps({
            "device_id": device_id(store),
            "plugin_id": plugin_id,
        }).encode("utf-8")
        req = Request(base + "/api/install", data=payload,
                      headers={"X-Token": token, "Content-Type": "application/json"})
        urlopen(req, timeout=8).read()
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
