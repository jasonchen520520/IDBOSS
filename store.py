# -*- coding: utf-8 -*-
# ==========================================================
# IDBOSS Console 2.0  —— 车机插件管理中心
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
import shutil
import socket
import zipfile
import tarfile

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

D = "/data/idboss"
P = os.path.join(D, "plugins")
S = os.path.join(D, "state")
K = os.path.join(D, "pkgs")
C = os.path.join(D, "catalog")
LOG = os.path.join(S, "store.log")
CONF = os.path.join(D, "store.conf")
HERE = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.join(HERE, "web")
PORT = 8091
VERSION = "2.0.0"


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
        return "manifest.json 不规范"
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
    {"k": ["歌词", "不显示", "歌名"], "t": "歌词/歌名不显示",
     "s": ["1) 放歌状态跑 lyric_probe.sh，看 49533 playbackItems",
           "2) 蓝牙只给歌名歌手，不给歌词，属正常",
           "3) 歌词要在线库或本地 lrc，按歌名歌手取",
           "4) 车机断网时只能用本地缓存"]},
    {"k": ["日夜", "不切换", "主题"], "t": "日夜模式不切换",
     "s": ["1) 确认 auto-day-night 插件状态运行中",
           "2) 原车设置里选「自动」",
           "3) 看插件日志有没有读到环境亮度",
           "4) 3001 为实验适配，不行就手动切"]},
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
        if path in ("/", "/index.html"):
            idx = os.path.join(WEB, "index.html")
            if os.path.exists(idx):
                return self._send(open(idx, "rb").read(), "text/html; charset=utf-8")
            return self._send("<h1>IDBOSS</h1><p>web/index.html 缺失</p>", "text/html; charset=utf-8")
        if path == "/api/state":
            if not self._auth():
                return self._json({"ok": False, "need_pin": True}, 401)
            pl, cver = scan_plugins()
            return self._json({
                "ok": True, "version": VERSION,
                "system": sysinfo(), "ports": ports(),
                "catalog_version": cver,
                "sync_time": conf_get("LAST_SYNC", ""),
                "plugins": pl,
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
        if path == "/api/sync":
            conf_set("LAST_SYNC", time.strftime("%Y-%m-%d %H:%M:%S"))
            pl, cver = scan_plugins()
            return self._json({"ok": True, "msg": "目录已刷新（本地）", "catalog_version": cver})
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
    log("console %s 启动，端口 %d" % (VERSION, PORT))
    print("IDBOSS Console %s on %d" % (VERSION, PORT))
    ThreadingServer(("0.0.0.0", PORT), H).serve_forever()


if __name__ == "__main__":
    main()
