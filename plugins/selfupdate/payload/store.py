# -*- coding: utf-8 -*-
# ==========================================================
# IDBOSS ID4 Console 2.0  —— 车机插件管理中心
# 网页： http://<车机IP>:8091
# 设计目标：比 BetterMEB 的插件页更好看、更全 —— 卡片式、分类筛选、
#          实时状态、版本比对、日志、系统面板、PIN 登录、诊断助手。
# 依赖：只用标准库，python2.7 / python3 均可。
# ==========================================================

from __future__ import print_function
import os
import sys
import json
import time
import re
import shutil
import socket
import zipfile
import tarfile
import threading
try:
    import market as MKT
except Exception as _e:
    MKT = None
    _MARKET_IMPORT_ERR = str(_e)

try:
    from http.server import BaseHTTPRequestHandler, HTTPServer
except ImportError:
    from BaseHTTPServer import BaseHTTPRequestHandler, HTTPServer

try:
    from socketserver import ThreadingMixIn
    class ThreadingServer(ThreadingMixIn, HTTPServer):
        daemon_threads = True
except Exception:
    ThreadingServer = HTTPServer

D = os.environ.get("IDBOSS_DIR", "/data/idboss")
P = os.path.join(D, "plugins")
S = os.path.join(D, "state")
K = os.path.join(D, "pkgs")
C = os.path.join(D, "catalog")
LOG = os.path.join(S, "store.log")
CONF = os.path.join(D, "store.conf")
HERE = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.join(HERE, "web")
PORT = int(os.environ.get("IDBOSS_PORT", "8091"))
VERSION = "2.3.11"
# 界面更新的地址也从市场源派生：默认 jsDelivr 加速，失败自动切 GitHub/fastly 兜底；环境变量 IDBOSS_UI_URL 可单独覆盖
DEFAULT_UI_URL = "https://cdn.jsdelivr.net/gh/jasonchen520520/IDBOSS-ID4@main/base/index.html"
UI_URL = os.environ.get("IDBOSS_UI_URL", "")


# ---------------- 基础 ----------------
def makedirs(p):
    try:
        os.makedirs(p)
    except Exception:
        pass


def log(msg):
    try:
        with open(LOG, "a") as f:
            f.write("[%s] %s\n" % (time.strftime("%Y-%m-%d %H:%M:%S"), msg))
    except Exception:
        pass


def conf_read():
    d = {}
    try:
        for line in open(CONF):
            if "=" in line:
                k, v = line.split("=", 1)
                d[k.strip()] = v.strip()
    except Exception:
        pass
    return d


def conf_get(key, default=""):
    return conf_read().get(key, default)


def conf_set(key, val):
    d = conf_read()
    d[key] = val
    try:
        with open(CONF, "w") as f:
            for k in d:
                f.write("%s=%s\n" % (k, d[k]))
    except Exception as e:
        log("写配置失败 %s" % e)


# ---------------- 目录（远程插件清单） ----------------
def _ui_path():
    return os.path.join(WEB, "index.html")


def _ui_ver(blob):
    m = re.search(br'name="idboss-ui" content="([^"]+)"', blob)
    return m.group(1).decode("utf-8", "ignore") if m else ""


def ui_local():
    p = _ui_path()
    d = {"ver": "", "size": 0, "path": p}
    try:
        b = open(p, "rb").read()
        d["size"] = len(b)
        d["ver"] = _ui_ver(b)
    except Exception:
        pass
    return d


def _ui_get(url, timeout=25):
    if "?" in url:
        url += "&t=%d" % int(time.time())
    else:
        url += "?t=%d" % int(time.time())
    try:
        from urllib.request import urlopen, Request
    except ImportError:
        from urllib2 import urlopen, Request
    req = Request(url, headers={"User-Agent": "IDBOSS/" + VERSION})
    return urlopen(req, timeout=timeout).read()


def _ui_candidates():
    """界面下载候选：未单独指定 IDBOSS_UI_URL 时，按市场源顺序拼 /base/index.html。"""
    seeds = []
    if UI_URL:
        seeds = [UI_URL]
    else:
        try:
            bases = MKT.market_urls(sys.modules[__name__]) if (MKT and hasattr(MKT, "market_urls")) else []
        except Exception:
            bases = []
        seeds = [b.rstrip("/") + "/base/index.html" for b in bases] or [DEFAULT_UI_URL]
    out = []
    for u in seeds:
        cands = MKT.url_candidates(u) if (MKT and hasattr(MKT, "url_candidates")) else [u]
        for c in cands:
            if c not in out:
                out.append(c)
    return out or [DEFAULT_UI_URL]


def ui_check(timeout=8):
    """只比对版本，不下载不写盘：告诉界面「本机多少、远端多少、要不要更新」。"""
    loc = ui_local()
    out = {"local": loc.get("ver", ""), "remote": "", "updatable": False, "err": ""}
    cands = _ui_candidates()
    for u in cands:
        try:
            data = _ui_get(u, timeout=timeout)
        except Exception as e:
            out["err"] = "%s" % e
            continue
        r = _ui_ver(data)
        if r:
            out["remote"] = r
            out["updatable"] = bool(not out["local"] or r > out["local"])
            out["err"] = ""
            break
    return out


def ui_update(force=False):
    loc = ui_local()
    cands = _ui_candidates()
    data, last = None, ""
    first = cands[0] if cands else ""
    for u in cands:
        try:
            data = _ui_get(u)
            if u != first:
                log("界面改走备用源：%s" % u.split("/")[2])
            break
        except Exception as e:
            last = "%s" % e
    if data is None:
        return {"ok": False, "msg": "拉不到新界面（所有下载源都不通）：%s" % last}
    if not data.startswith(b"<!doctype") or len(data) < 20000 or b"IDBOSS" not in data:
        return {"ok": False, "msg": "下载内容不对，已放弃（%d 字节）" % len(data)}
    rver = _ui_ver(data)
    if not rver:
        return {"ok": False, "msg": "远端页面没有版本号，已放弃（可能拿到缓存旧页）"}
    if loc["ver"] and rver < loc["ver"]:
        return {"ok": False, "msg": "远端版本 %s 比本机 %s 旧（下载源缓存没刷新），过几分钟再试" % (rver, loc["ver"])}
    if rver == loc["ver"] and not force:
        return {"ok": True, "same": True, "ver": rver, "msg": "已是最新（%s）" % rver}
    try:
        if os.path.exists(_ui_path()):
            shutil.copy2(_ui_path(), _ui_path() + ".bak-" + time.strftime("%Y%m%d-%H%M%S"))
        tmp = _ui_path() + ".new"
        with open(tmp, "wb") as f:
            f.write(data)
        os.rename(tmp, _ui_path())
    except Exception as e:
        return {"ok": False, "msg": "写入失败：%s" % e}
    try:
        bs = sorted([x for x in os.listdir(WEB) if x.startswith("index.html.bak-")])
        for x in bs[:-3]:
            os.remove(os.path.join(WEB, x))
    except Exception:
        pass
    log("界面更新 %s -> %s %d字节" % (loc["ver"], rver, len(data)))
    return {"ok": True, "updated": True, "from": loc["ver"], "to": rver,
            "bytes": len(data),
            "msg": "界面已更新到 %s（%d KB），刷新页面生效" % (rver or "新版", len(data) // 1024)}


def ui_restore():
    try:
        bs = sorted([x for x in os.listdir(WEB) if x.startswith("index.html.bak-")])
    except Exception:
        bs = []
    if not bs:
        return {"ok": False, "msg": "没有可恢复的备份"}
    try:
        shutil.copy2(os.path.join(WEB, bs[-1]), _ui_path())
        v = ui_local()["ver"]
        return {"ok": True, "msg": "已恢复到 %s（%s）" % (bs[-1].replace("index.html.bak-", ""), v), "ver": v}
    except Exception as e:
        return {"ok": False, "msg": "恢复失败：%s" % e}


def parse_catalog():
    """解析 catalog/plugins.tsv：id 名称 分类 版本 类型 描述 说明"""
    path = os.path.join(C, "plugins.tsv")
    items = {}
    ver = ""
    if not os.path.exists(path):
        return items, ver
    try:
        with open(path) as f:
            lines = [x.rstrip("\n") for x in f.readlines() if x.strip()]
    except Exception:
        return items, ver
    if lines and lines[0].startswith("hmi-plugin-catalog"):
        ver = lines[0].strip()
        lines = lines[1:]
    for ln in lines:
        parts = ln.split("\t")
        while len(parts) < 7:
            parts.append("")
        items[parts[0]] = {
            "id": parts[0], "name": parts[1], "cat": parts[2],
            "version": parts[3], "type": parts[4],
            "desc": parts[5], "note": parts[6],
        }
    return items, ver


def read_manifest(d):
    try:
        with open(os.path.join(d, "manifest.json")) as f:
            return json.load(f)
    except Exception:
        return None


def write_manifest(d, data):
    try:
        with open(os.path.join(d, "manifest.json"), "w") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
            f.write("\n")
        return True
    except Exception:
        return False


def alive(pat):
    if not pat:
        return None
    try:
        for pid in os.listdir("/proc"):
            if not pid.isdigit():
                continue
            try:
                with open("/proc/%s/cmdline" % pid, "rb") as f:
                    cmd = f.read().replace(b"\x00", b" ").decode("utf-8", "ignore")
            except Exception:
                continue
            if pat in cmd:
                return int(pid)
    except Exception:
        return None
    return None


def scan_plugins():
    cat, cver = parse_catalog()
    out = []
    if not os.path.isdir(P):
        return out, cver
    for name in sorted(os.listdir(P)):
        d = os.path.join(P, name)
        if not os.path.isdir(d):
            continue
        m = read_manifest(d)
        if not m:
            continue
        pid = m.get("id", name)
        meta = cat.get(pid, {})
        runpid = alive(m.get("match") or "")
        run = bool(runpid)
        if not run:
            pf = os.path.join(S, "%s.pid" % pid)
            try:
                if os.path.exists(pf):
                    run = os.path.isdir("/proc/%s" % open(pf).read().strip())
                    runpid = int(open(pf).read().strip())
            except Exception:
                run = False
        newver = meta.get("version", "")
        out.append({
            "id": pid,
            "dir": name,
            "name": m.get("name") or meta.get("name") or name,
            "cat": meta.get("cat") or m.get("cat", "") or "其他",
            "ver": str(m.get("version", "")),
            "newver": newver,
            "updatable": bool(newver and str(m.get("version", "")) != newver),
            "type": meta.get("type", ""),
            "desc": m.get("desc") or meta.get("desc", ""),
            "note": meta.get("note", ""),
            "enabled": bool(m.get("enabled", False)),
            "run": run,
            "pid": runpid or 0,
            "intv": m.get("interval", ""),
            "match": m.get("match", ""),
        })
    return out, cver


# ---------------- 远程市场（IDBoss 仓库） ----------------
_MKT_LOCK = threading.Lock()
_MKT_CACHE = {"ts": 0, "last_try": 0, "plugins": [], "err": "", "updated": ""}
_MKT_CACHE_FILE = os.path.join(S, "market_cache.json")


def _load_market_cache():
    try:
        d = json.load(open(_MKT_CACHE_FILE))
        if isinstance(d.get("plugins"), list):
            _MKT_CACHE["plugins"] = d["plugins"]
            _MKT_CACHE["ts"] = float(d.get("ts") or 0)
            _MKT_CACHE["err"] = ""
            _MKT_CACHE["updated"] = str(d.get("updated") or "")
    except Exception:
        pass


DIAG = "/data/idboss/state/.mktdiag"


def remote_plugins(force=False):
    """拉取远程 index.json 并缓存；失败返回旧缓存，不阻塞每次刷新。"""
    if MKT is None:
        return [], "market.py 缺失"
    now = time.time()
    tcall = now
    with _MKT_LOCK:
        if not _MKT_CACHE["ts"] and not _MKT_CACHE["plugins"]:
            _load_market_cache()
        if not force and _MKT_CACHE["plugins"] and now - _MKT_CACHE["ts"] < 300:
            if os.path.exists(DIAG):
                log("市场命中缓存 force=%s" % force)
            return _MKT_CACHE["plugins"], _MKT_CACHE["err"]
        if not force and _MKT_CACHE["last_try"] and now - _MKT_CACHE["last_try"] < 25 and not _MKT_CACHE["plugins"]:
            return slice_plugins(_MKT_CACHE["plugins"]), _MKT_CACHE["err"]
        _MKT_CACHE["last_try"] = now
        try:
            _tf = time.time()
            remote, err = MKT.fetch_index(sys.modules[__name__], force=force)
            log("商店同步 force=%s 取清单 %.2fs 整段 %.2fs" % (force, time.time()-_tf, time.time()-tcall))
        except Exception as e:
            remote, err = [], "拉取市场失败：%s" % e
        if remote and not err:
            _MKT_CACHE["plugins"] = remote
            _MKT_CACHE["ts"] = now
            _MKT_CACHE["err"] = ""
            try:
                _MKT_CACHE["updated"] = MKT.last_updated() or _MKT_CACHE.get("updated", "")
            except Exception:
                pass
            try:
                with open(_MKT_CACHE_FILE, "w") as f:
                    json.dump({"ts": now, "updated": _MKT_CACHE.get("updated", ""), "plugins": remote}, f, ensure_ascii=False)
            except Exception:
                pass
            return remote, ""
        _MKT_CACHE["err"] = err or "市场清单为空"
        return slice_plugins(_MKT_CACHE["plugins"]), _MKT_CACHE["err"]


def slice_plugins(pl):
    return list(pl) if pl else []


def net_mode():
    if MKT is None:
        return "offline"
    try:
        if MKT._has_wifi():
            return "wifi"
        if MKT.allow_cellular(sys.modules[__name__]):
            return "cellular"
    except Exception:
        pass
    return "offline"


# ---------------- 系统信息 ----------------
def sysinfo():
    info = {"host": "", "ip": "", "fw": "", "uptime": "", "mem": "", "disk": "", "load": "", "temp": ""}
    try:
        info["host"] = socket.gethostname()
    except Exception:
        pass
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("10.255.255.255", 1))
        info["ip"] = s.getsockname()[0]
        s.close()
    except Exception:
        pass
    for fn in ("/etc/version", "/lge/version", "/data/idboss/.fw"):
        try:
            v = open(fn).read().strip().split("\n")[0]
            if v:
                info["fw"] = v
                break
        except Exception:
            pass
    try:
        up = float(open("/proc/uptime").read().split()[0])
        info["uptime"] = "%d 天 %d 小时" % (up // 86400, (up % 86400) // 3600)
    except Exception:
        pass
    try:
        mem = {}
        for line in open("/proc/meminfo"):
            k = line.split(":")[0]
            v = line.split(":")[1].strip().split()[0]
            mem[k] = int(v)
        tot = mem.get("MemTotal", 0) / 1024.0
        avail = mem.get("MemAvailable", mem.get("MemFree", 0)) / 1024.0
        info["mem"] = "%.0f / %.0f MB" % (tot - avail, tot)
    except Exception:
        pass
    try:
        st = os.statvfs("/data")
        tot = st.f_blocks * st.f_frsize / 1048576.0
        free = st.f_bavail * st.f_frsize / 1048576.0
        info["disk"] = "%.0f / %.0f MB" % (tot - free, tot)
    except Exception:
        pass
    try:
        la = open("/proc/loadavg").read().split()
        info["load"] = " / ".join(la[:3])
    except Exception:
        pass
    try:
        import glob
        for t in glob.glob("/sys/class/thermal/thermal_zone*/temp"):
            v = int(open(t).read().strip())
            if v > 1000:
                v = v / 1000
            if 0 < v < 120:
                info["temp"] = "%d ℃" % v
                break
    except Exception:
        pass
    return info


def ports():
    res = {}
    for p in (22, 4445, 8090, 8091):
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.settimeout(0.4)
        try:
            res[str(p)] = (s.connect_ex(("127.0.0.1", p)) == 0)
        except Exception:
            res[str(p)] = False
        finally:
            s.close()
    return res


# ---------------- 动作 ----------------
def kill_plugin(pid, d):
    try:
        m = read_manifest(d) or {}
        pat = m.get("match") or ""
        found = alive(pat)
        if found:
            os.kill(found, 9)
            return True
        pf = os.path.join(S, "%s.pid" % pid)
        if os.path.exists(pf):
            os.kill(int(open(pf).read().strip()), 9)
            return True
    except Exception as e:
        log("停进程出错 %s" % e)
    return False


def set_enabled(dirname, on):
    d = os.path.join(P, dirname)
    m = read_manifest(d)
    if not m:
        return "没有这个插件"
    m["enabled"] = bool(on)
    if not write_manifest(d, m):
        return "写 manifest 失败"
    pid = m.get("id", dirname)
    if on:
        # 交给框架拉起（watchdog 20 秒内），同时试一次直接启动
        for cmd in ("idboss start %s", "/data/idboss/idboss.sh start %s"):
            try:
                if os.system(cmd % pid) == 0:
                    break
            except Exception:
                pass
        log("启用 %s" % pid)
        return "%s 已启用" % pid
    kill_plugin(pid, d)
    log("停用 %s" % pid)
    return "%s 已停用" % pid


def restart_if_running(dirname):
    """更新/覆盖后：在跑的插件立刻换新代码，不用让人再去点重启。"""
    d = os.path.join(P, dirname)
    m = read_manifest(d) or {}
    if not m or not m.get("enabled"):
        return ""
    pid = m.get("id", dirname)
    pat = m.get("match") or ""
    pf = os.path.join(S, "%s.pid" % pid)
    running = bool(pat and alive(pat)) or os.path.exists(pf)
    if not running:
        return ""
    kill_plugin(pid, d)
    time.sleep(0.6)
    # 清掉 120 秒启动冷却，否则刚更新完的插件会被框架压着不起
    for sfx in (".try", ".failed"):
        try:
            os.remove(os.path.join(S, pid + sfx))
        except Exception:
            pass
    for cmd in ("idboss start %s", "/data/idboss/idboss.sh start %s"):
        try:
            if os.system(cmd % pid) == 0:
                break
        except Exception:
            pass
    log("更新后重启 %s" % pid)
    return "，已重启"


def uninstall(dirname):
    d = os.path.join(P, dirname)
    if not os.path.isdir(d):
        return "没有这个插件"
    m = read_manifest(d) or {}
    pid = m.get("id", dirname)
    m["enabled"] = False
    write_manifest(d, m)
    kill_plugin(pid, d)
    trash = os.path.join(D, "trash")
    makedirs(trash)
    dst = os.path.join(trash, "%s-%s" % (pid, time.strftime("%Y%m%d-%H%M%S")))
    try:
        shutil.move(d, dst)
    except Exception as e:
        return "卸载失败 %s" % e
    for ext in ("pid", "log", "try", "gen"):
        try:
            f = os.path.join(S, "%s.%s" % (pid, ext))
            if os.path.exists(f):
                os.remove(f)
        except Exception:
            pass
    log("卸载 %s -> %s" % (pid, dst))
    return "%s 已卸载，备份在 trash" % pid


def install_pkg(path):
    tmp = os.path.join(D, ".unpack")
    shutil.rmtree(tmp, ignore_errors=True)
    makedirs(tmp)
    try:
        if path.lower().endswith(".zip"):
            zipfile.ZipFile(path).extractall(tmp)
        elif path.endswith((".tar.gz", ".tgz", ".tar")):
            tarfile.open(path).extractall(tmp)
        else:
            return "只认 zip / tar.gz"
    except Exception as e:
        return "解包失败 %s" % e
    root = tmp
    if not os.path.exists(os.path.join(root, "manifest.json")):
        subs = [x for x in os.listdir(tmp) if os.path.isdir(os.path.join(tmp, x))]
        if len(subs) == 1 and os.path.exists(os.path.join(tmp, subs[0], "manifest.json")):
            root = os.path.join(tmp, subs[0])
        else:
            return "包里没有 manifest.json"
    m = read_manifest(root)
    if not m or not m.get("id"):
        shutil.rmtree(tmp, ignore_errors=True)
        return "manifest.json 不规范"
    ent = m.get("entrypoint")
    if ent and not os.path.exists(os.path.join(root, ent)):
        shutil.rmtree(tmp, ignore_errors=True)
        return "包里缺入口脚本 %s" % ent
    if not ent and not m.get("run"):
        shutil.rmtree(tmp, ignore_errors=True)
        return "manifest 没写 entrypoint 或 run，装上起不来"
    dst = os.path.join(P, m["id"])
    if os.path.isdir(dst):
        shutil.rmtree(dst, ignore_errors=True)
    shutil.copytree(root, dst)
    for n in ("run.sh", "cleanup.sh"):
        f = os.path.join(dst, n)
        if os.path.exists(f):
            try:
                os.chmod(f, 0o755)
            except Exception:
                pass
    shutil.rmtree(tmp, ignore_errors=True)
    log("安装 %s" % m["id"])
    return "已安装 %s" % m.get("name", m["id"])


def tail(path, n=200):
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            size = f.tell()
            f.seek(max(0, size - n * 400))
            data = f.read().decode("utf-8", "ignore").splitlines()
            return "\n".join(data[-n:])
    except Exception:
        return ""


# ---------------- 诊断助手（本地规则库，不联网） ----------------
RULES = [
    {"k": ["hud", "抬头", "不显示", "黑"], "t": "HUD 不出画面",
     "s": ["1) hud_test.sh check，看 AR 进程里有没有 hud_inject",
           "2) 没有就先装注入库并重启 AR",
           "3) 有库再 hud_test.sh solid 写纯色帧，HUD 整块变色即通道通",
           "4) 仍不变色：查 /dev/shm 是否可写、帧文件 seq 是否在变"]},
    {"k": ["carlife", "连不上", "无线", "断"], "t": "CarLife 连不上",
     "s": ["1) 确认车机端 CarLife 应用在跑、热点已开",
           "2) 手机端清缓存重连，蓝牙先配对再发起",
           "3) netstat -lntp 看 49533 与 smartlink 进程",
           "4) 车机内存不足时先卸无用插件"]},
    {"k": ["ssh", "连不上", "失联", "22"], "t": "SSH 连不上",
     "s": ["1) 确认连的是车机热点 10.173.189.x，不是家里路由",
           "2) Test-NetConnection 车机IP -Port 22",
           "3) 不通走 4445 兜底 shell 进去查 sshd-persistent",
           "4) 再不通插键盘到 C 口，root 空密码进控制台"]},
    {"k": ["插件", "不启动", "没跑", "启动"], "t": "插件装了不跑",
     "s": ["1) idboss list 看 enabled 状态",
           "2) 看 /data/idboss/state/<id>.log 最后 50 行",
           "3) manifest 里 match 字段要和真实进程命令行对得上",
           "4) 手动 sh run.sh 跑一次，报错按日志改"]},
    {"k": ["360", "不弹", "雷达", "影像"], "t": "360 不自动弹画面",
     "s": ["1) 设置里开「安心避障」（D 挡 <30km/h 靠近障碍物自动弹）",
           "2) 开「安心转向」（<15km/h 打灯弹对应侧）",
           "3) 超过 22km/h 会自动退出，属正常",
           "4) 手动点中控左下角全景按钮试一次"]},
    {"k": ["歌词", "不显示", "歌名"], "t": "HUD 歌词不显示",
     "s": ["1) 确认只启用了对应插件：蓝牙歌词 hud-bt-lyric / CarLife 歌词 hud-carlife-lyric",
           "2) 首次先驻车 P 挡执行插件目录 install.sh 装 HUD 注入本体，看到 INJECT_OK",
           "3) 蓝牙歌词检查 /data/idboss/py311/bin/python3 -V 正常；CarLife 要连上并播放歌曲",
           "4) 看 /data/local/hud/bt_watcher.log、carlife_watcher.log 与 hud_doctor.sh 输出"]},
    {"k": ["天气", "卡片", "温度"], "t": "天气卡不显示",
     "s": ["1) sh /data/local/weather/weather_kick.sh check 看 route/dns/net/tile 四行",
           "2) 看 /data/local/weather/weather_kick.log 是否有 kick: done status=available",
           "3) 冷启动后不要手点，等 30~90 秒看卡片",
           "4) 补数时会闪约 6 秒天气界面，属正常"]},
    {"k": ["卡", "慢", "卡顿"], "t": "车机卡顿",
     "s": ["1) 看系统页负载与内存，负载长期 >4 就不正常",
           "2) 停掉不用的插件，逐个排查",
           "3) dmesg 看有没有反复重连/中断风暴",
           "4) 断电锁车 5 分钟再上电"]},
    {"k": ["断电", "重启", "丢了", "自启"], "t": "断电后插件/SSH 丢了",
     "s": ["1) systemctl is-active idboss-core.service sshd-persistent",
           "2) 看 hook 有没有写进 wlan_startup.sh 第 2 行",
           "3) 手动 sh /data/lge/wlan/hook.sh 再 reboot",
           "4) 三个文件别改：serve.sh / hook.sh / wlan_startup.sh"]},
]


def ask(q):
    q = (q or "").lower()
    best = None
    score = 0
    for r in RULES:
        s = sum(1 for k in r["k"] if k.lower() in q)
        if s > score:
            score, best = s, r
    if best:
        return {"title": best["t"], "steps": best["s"]}
    return {"title": "没匹配到", "steps": [
        "换个说法描述现象，比如「HUD 不出画面」「CarLife 连不上」「插件不启动」",
        "或者直接看「日志」页，把报错行发出来"]}


# ---------------- HTTP ----------------
def jdump(obj):
    s = json.dumps(obj, ensure_ascii=False)
    if not isinstance(s, bytes):
        s = s.encode("utf-8")
    return s


def parse_multipart(body, ctype):
    """返回 [(filename, bytes)]，兼容 py2/py3，不依赖 cgi"""
    out = []
    if "boundary=" not in ctype:
        return out
    b = ctype.split("boundary=", 1)[1].strip().strip('"')
    sep = b"--" + b.encode() if isinstance(b, str) else b"--" + b
    for part in body.split(sep):
        if b"Content-Disposition" not in part:
            continue
        head, _, data = part.partition(b"\r\n\r\n")
        fn = ""
        for kv in head.replace(b"\r\n", b";").split(b";"):
            kv = kv.strip()
            if kv.lower().startswith(b"filename="):
                fn = kv.split(b"=", 1)[1].strip().strip(b'"').decode("utf-8", "ignore")
        if fn:
            out.append((os.path.basename(fn), data.rstrip(b"\r\n-")))
    return out


class H(BaseHTTPRequestHandler):
    server_version = "IDBOSSCONSOLE/" + VERSION

    def log_message(self, fmt, *args):
        pass

    def _send(self, body, ctype="application/json; charset=utf-8", code=200):
        if not isinstance(body, bytes):
            body = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        try:
            self.wfile.write(body)
        except Exception:
            pass

    def _json(self, obj, code=200):
        self._send(jdump(obj), code=code)

    def _auth(self):
        pin = conf_get("PIN", "")
        if not pin:
            return True
        got = self.headers.get("X-PIN") or ""
        if not got:
            qs = self.path.split("?", 1)[1] if "?" in self.path else ""
            for kv in qs.split("&"):
                if kv.startswith("pin="):
                    got = kv.split("=", 1)[1]
        return got == pin

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path == "/api/uiinfo":
            if not self._auth():
                return self._json({"ok": False, "need_pin": True}, 401)
            chk = {}
            try:
                chk = ui_check()
            except Exception as e:
                chk = {"err": "%s" % e}
            return self._json({"ok": True, "local": ui_local(), "check": chk, "url": UI_URL or DEFAULT_UI_URL})
        if path in ("/", "/index.html"):
            idx = os.path.join(WEB, "index.html")
            if os.path.exists(idx):
                return self._send(open(idx, "rb").read(), "text/html; charset=utf-8")
            return self._send("<h1>IDBOSS</h1><p>web/index.html 缺失</p>", "text/html; charset=utf-8")
        if path == "/api/sources":
            if not self._auth():
                return self._json({"ok": False, "need_pin": True}, 401)
            cur = MKT.source_key(sys.modules[__name__]) if MKT else "cn"
            lst = MKT.source_list() if MKT else []
            return self._json({"ok": True, "current": cur, "sources": lst})
        if path == "/api/state":
            if not self._auth():
                return self._json({"ok": False, "need_pin": True}, 401)
            pl, cver = scan_plugins()
            remote, rerr = remote_plugins(False)
            merged, available = MKT.merge_remote(pl, remote) if MKT else (pl, [])
            return self._json({
                "ok": True, "version": VERSION,
                "system": sysinfo(), "ports": ports(),
                "catalog_version": cver,
                "market_updated": (MKT.last_updated() if MKT else ""),
                "sync_time": conf_get("LAST_SYNC", ""),
                "plugins": merged,
                "available": available,
                "net": net_mode(),
                "market_error": rerr,
                "pin_set": bool(conf_get("PIN", "")),
            })
        if path == "/api/log":
            if not self._auth():
                return self._json({"ok": False, "need_pin": True}, 401)
            which = "store"
            qs = self.path.split("?", 1)[1] if "?" in self.path else ""
            for kv in qs.split("&"):
                if kv.startswith("id="):
                    which = kv.split("=", 1)[1]
            f = LOG if which == "store" else os.path.join(S, "%s.log" % which)
            return self._json({"ok": True, "file": f, "text": tail(f, 300)})
        return self._json({"ok": False, "error": "no route"}, 404)

    def do_POST(self):
        path = self.path.split("?", 1)[0]
        ln = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(ln) if ln else b""
        if path == "/api/login":
            try:
                d = json.loads(body.decode("utf-8"))
            except Exception:
                d = {}
            pin = conf_get("PIN", "")
            if not pin:
                # 首次设置
                newpin = (d.get("pin") or "").strip()
                if newpin:
                    conf_set("PIN", newpin)
                    return self._json({"ok": True, "msg": "PIN 已设置"})
                return self._json({"ok": True, "msg": "未设 PIN"})
            if (d.get("pin") or "").strip() == pin:
                return self._json({"ok": True})
            return self._json({"ok": False, "msg": "PIN 不对"}, 401)
        if not self._auth():
            return self._json({"ok": False, "need_pin": True}, 401)
        if path == "/api/uiupdate":
            try:
                d = json.loads(body.decode("utf-8"))
            except Exception:
                d = {}
            return self._json(ui_update(bool(d.get("force"))))
        if path == "/api/uireset":
            return self._json(ui_restore())
        if path == "/api/act":
            try:
                d = json.loads(body.decode("utf-8"))
            except Exception:
                d = {}
            act, pid = d.get("act"), d.get("id")
            if act in ("start", "stop"):
                return self._json({"ok": True, "msg": set_enabled(pid, act == "start")})
            if act == "uninstall":
                return self._json({"ok": True, "msg": uninstall(pid)})
            return self._json({"ok": False, "msg": "未知动作"})
        if path == "/api/source":
            try:
                d = json.loads(body.decode("utf-8"))
            except Exception:
                d = {}
            key = str(d.get("key") or "")
            valid = [x[0] for x in getattr(MKT, "SOURCE_PRESETS", [])] if MKT else []
            if key not in valid:
                return self._json({"ok": False, "msg": "没有这个下载源"})
            conf_set("MARKET_SOURCE", key)
            conf_set("MARKET_URL", "")
            conf_set("MARKET_FALLBACK_URLS", "")
            try:
                if MKT and hasattr(MKT, "_reset_cache"):
                    MKT._reset_cache()
            except Exception:
                pass
            nm = next((x[1] for x in MKT.SOURCE_PRESETS if x[0] == key), key) if MKT else key
            return self._json({"ok": True, "key": key, "msg": "下载源已切换为：" + nm})
        if path == "/api/sync":
            conf_set("LAST_SYNC", time.strftime("%Y-%m-%d %H:%M:%S"))
            pl, cver = scan_plugins()
            remote, rerr = remote_plugins(True)
            merged, available = MKT.merge_remote(pl, remote) if MKT else (pl, [])
            msg = ("市场已同步：%d 个可装" % len(available)) if not rerr else ("本地已刷新；" + rerr)
            return self._json({"ok": True, "msg": msg, "catalog_version": cver,
                               "market_updated": (MKT.last_updated() if MKT else ""),
                               "plugins": merged, "available": available})
        if path == "/api/market":
            remote, err = remote_plugins(True)
            pl, cver = scan_plugins()
            merged, available = MKT.merge_remote(pl, remote) if MKT else (pl, [])
            if not err:
                conf_set("LAST_SYNC", time.strftime("%Y-%m-%d %H:%M:%S"))
            return self._json({"ok": not err,
                               "msg": ("市场已同步：%d 个可装" % len(available)) if not err else err,
                               "available": available, "plugins": merged})
        if path == "/api/market/install":
            try:
                d = json.loads(body.decode("utf-8"))
            except Exception:
                d = {}
            pid = d.get("id")
            remote, err = remote_plugins(False)
            if err and not remote:
                remote, err = remote_plugins(True)
            target = next((x for x in remote if x.get("id") == pid and x.get("status") in ("verified", "listed")), None)
            if not target:
                return self._json({"ok": False, "msg": "市场里没有这个插件（不在已上架清单）"})
            ok, msg = MKT.download_and_install(sys.modules[__name__], target)
            if ok:
                m = read_manifest(os.path.join(P, target["id"])) or {}
                if not m.get("enabled"):
                    msg += "（点「启用」开机自动拉起）"
                elif m.get("run_once"):
                    _ = os.system("( sleep 3; idboss start %s >/dev/null 2>&1 ) &" % target["id"])
                    msg += "（3 秒后自动跑一次新版，约 30 秒后刷新页面）"
                else:
                    msg += restart_if_running(target["id"])
            return self._json({"ok": ok, "msg": msg})
        if path == "/api/install":
            ct = self.headers.get("Content-Type", "")
            files = parse_multipart(body, ct)
            if not files:
                return self._json({"ok": False, "msg": "没收到文件"})
            makedirs(K)
            msgs = []
            for fn, data in files:
                dst = os.path.join(K, fn)
                with open(dst, "wb") as f:
                    f.write(data)
                msgs.append(install_pkg(dst))
            return self._json({"ok": True, "msg": "；".join(msgs)})
        if path == "/api/ask":
            try:
                d = json.loads(body.decode("utf-8"))
            except Exception:
                d = {}
            return self._json({"ok": True, "answer": ask(d.get("q", ""))})
        return self._json({"ok": False, "error": "no route"}, 404)


def main():
    for p in (K, S, P, C):
        makedirs(p)
    try:
        if MKT and hasattr(MKT, "warm"):
            MKT.warm(sys.modules[__name__])
    except Exception:
        pass
    log("console %s 启动，端口 %d" % (VERSION, PORT))
    print("IDBOSS Console %s on %d" % (VERSION, PORT))
    ThreadingServer(("0.0.0.0", PORT), H).serve_forever()


if __name__ == "__main__":
    main()
