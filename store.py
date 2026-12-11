# -*- coding: utf-8 -*-
# ==========================================================
# 插件商店（车机本地网页版）
# 手机/电脑浏览器打开 http://<车机IP>:8091
#   - 看已装插件、运行状态
#   - 上传插件包（zip / tar.gz），自动装进框架
#   - 一键启用 / 禁用 / 卸载
# 包格式跟 BetterMEB 一样：目录里有 manifest.json + run.sh 就行
# python2.7 / python3 都能跑
# ==========================================================

from __future__ import print_function
import os
import sys
import cgi
import time
import shutil
import zipfile
import tarfile

try:
    from html import escape as _escape
except ImportError:
    from cgi import escape as _escape

try:
    from http.server import BaseHTTPRequestHandler, HTTPServer
except ImportError:
    from BaseHTTPServer import BaseHTTPRequestHandler, HTTPServer

try:
    from urllib.parse import unquote as _unquote
except ImportError:
    from urllib import unquote as _unquote

D = "/data/idboss"
P = D + "/plugins"
S = D + "/state"
K = D + "/pkgs"
LOG = S + "/store.log"
CONF = D + "/store.conf"
PORT = 8091


def conf_get(key, default=""):
    try:
        for line in open(CONF):
            if "=" in line:
                k, v = line.split("=", 1)
                if k.strip() == key:
                    return v.strip()
    except Exception:
        pass
    return default


def conf_set(key, val):
    data = {}
    try:
        for line in open(CONF):
            if "=" in line:
                k, v = line.split("=", 1)
                data[k.strip()] = v.strip()
    except Exception:
        pass
    data[key] = val
    try:
        with open(CONF, "w") as f:
            for k, v in data.items():
                f.write("%s=%s\n" % (k, v))
    except Exception as e:
        log("写配置失败 %s" % e)


def http_get(url, timeout=30):
    """下载到内存，返回 bytes"""
    try:
        from urllib.request import urlopen
    except ImportError:
        from urllib2 import urlopen
    r = urlopen(url, timeout=timeout)
    try:
        return r.read()
    finally:
        try:
            r.close()
        except Exception:
            pass


def remote_catalog():
    url = conf_get("CATALOG_URL")
    if not url:
        return None, "还没填商店地址"
    try:
        raw = http_get(url, 20)
    except Exception as e:
        return None, "拉不到商店：%s" % e
    import json
    try:
        d = json.loads(raw.decode("utf-8", "ignore"))
    except Exception as e:
        return None, "商店格式不对：%s" % e
    if isinstance(d, dict):
        items = d.get("plugins", [])
    else:
        items = d
    return items, "" 


def esc(s):
    try:
        return _escape(s, quote=True)
    except Exception:
        return _escape(str(s))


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


def read_manifest(d):
    import json
    m = os.path.join(d, "manifest.json")
    try:
        with open(m) as f:
            return json.load(f)
    except Exception:
        return None


def write_enabled(d, on):
    import json
    m = os.path.join(d, "manifest.json")
    try:
        with open(m) as f:
            data = json.load(f)
        data["enabled"] = bool(on)
        with open(m, "w") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
            f.write("\n")
        return True
    except Exception as e:
        log("改 enabled 失败 %s" % e)
        return False


def kill_plugin(pid, d):
    """按 match 或 pid 文件把插件进程杀掉"""
    try:
        m = read_manifest(d) or {}
        pat = m.get("match") or ""
        if pat:
            for p in os.listdir("/proc"):
                if not p.isdigit():
                    continue
                try:
                    with open("/proc/%s/cmdline" % p, "rb") as f:
                        c = f.read().replace(b"\x00", b" ").decode("utf-8", "ignore")
                except Exception:
                    continue
                if pat in c:
                    os.kill(int(p), 9)
        else:
            pf = os.path.join(S, "%s.pid" % pid)
            if os.path.exists(pf):
                os.kill(int(open(pf).read().strip()), 9)
        return True
    except Exception as e:
        log("停进程出错 %s" % e)
        return False


def uninstall(d):
    """卸载：先禁用 + 杀进程，再把目录挪进 trash（不硬删，能捞回来）"""
    pid = (read_manifest(d) or {}).get("id") or os.path.basename(d)
    write_enabled(d, False)
    kill_plugin(pid, d)
    trash = os.path.join(D, "trash")
    makedirs(trash)
    dst = os.path.join(trash, "%s-%s" % (pid, time.strftime("%Y%m%d-%H%M%S")))
    try:
        shutil.move(d, dst)
    except Exception as e:
        log("挪目录失败 %s" % e)
        return ""
    for ext in ("pid", "log", "try", "gen"):
        f = os.path.join(S, "%s.%s" % (pid, ext))
        try:
            if os.path.exists(f):
                os.remove(f)
        except Exception:
            pass
    log("卸载 %s -> %s" % (pid, dst))
    return dst


def proc_alive(pat):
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
                return True
    except Exception:
        return None
    return False


def scan_plugins():
    out = []
    if not os.path.isdir(P):
        return out
    for name in sorted(os.listdir(P)):
        d = os.path.join(P, name)
        if not os.path.isdir(d):
            continue
        m = read_manifest(d)
        if not m:
            continue
        pid = os.path.join(S, "%s.pid" % m.get("id", name))
        run = False
        match = m.get("match") or ""
        if match:
            run = bool(proc_alive(match))
        elif os.path.exists(pid):
            try:
                run = os.path.isdir("/proc/%s" % open(pid).read().strip())
            except Exception:
                run = False
        out.append({
            "dir": name,
            "id": m.get("id", name),
            "name": m.get("name", name),
            "enabled": bool(m.get("enabled", False)),
            "run": run,
            "desc": m.get("desc", ""),
        })
    return out


def install_pkg(path):
    """把包解开装进框架，返回 (ok, msg)"""
    tmp = os.path.join(D, ".unpack")
    if os.path.isdir(tmp):
        shutil.rmtree(tmp, ignore_errors=True)
    makedirs(tmp)
    try:
        if path.lower().endswith(".zip"):
            z = zipfile.ZipFile(path)
            z.extractall(tmp)
            z.close()
        elif path.endswith((".tar.gz", ".tgz", ".tar")):
            t = tarfile.open(path)
            try:
                t.extractall(tmp)
            finally:
                t.close()
        else:
            return False, "只认 zip / tar.gz 包"
    except Exception as e:
        return False, "解包失败：%s" % e

    root = tmp
    if not os.path.exists(os.path.join(root, "manifest.json")):
        sub = [x for x in os.listdir(tmp) if os.path.isdir(os.path.join(tmp, x))]
        if len(sub) == 1 and os.path.exists(os.path.join(tmp, sub[0], "manifest.json")):
            root = os.path.join(tmp, sub[0])
        else:
            return False, "包里没有 manifest.json"

    m = read_manifest(root)
    if not m or not m.get("id"):
        return False, "manifest.json 不规范（缺 id）"
    pid = m["id"]
    dst = os.path.join(P, pid)
    if os.path.isdir(dst):
        log("覆盖安装 %s" % pid)
        shutil.rmtree(dst, ignore_errors=True)
    try:
        shutil.copytree(root, dst)
    except Exception as e:
        return False, "复制失败：%s" % e
    for n in ("run.sh", "cleanup.sh"):
        f = os.path.join(dst, n)
        if os.path.exists(f):
            try:
                os.chmod(f, 0o755)
            except Exception:
                pass
    shutil.rmtree(tmp, ignore_errors=True)
    log("安装完成 %s" % pid)
    return True, "已安装：%s（20 秒内自动拉起）" % m.get("name", pid)


class H(BaseHTTPRequestHandler):
    server_version = "IDBOSSStore"

    def log_message(self, fmt, *args):
        sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))

    def q(self, name, default=""):
        qs = self.path.split("?", 1)[1] if "?" in self.path else ""
        val = default
        for kv in qs.split("&"):
            if "=" in kv:
                k, v = kv.split("=", 1)
                if k == name:
                    val = _unquote(v)
        return val

    def send_html(self, body, code=200):
        data = body if isinstance(body, bytes) else body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def page(self, msg=""):
        pl = scan_plugins()
        rows = []
        for p in pl:
            dot = "&#128994;" if p["run"] else ("&#9898;&#65039;" if p["enabled"] else "&#9899;&#65039;")
            st = "运行中" if p["run"] else ("已启用·停" if p["enabled"] else "已禁用")
            act = ('<a class="btn off" href="/toggle?id=%s&v=0">禁用</a>' % p["dir"]
                   if p["enabled"] else
                   '<a class="btn" href="/toggle?id=%s&v=1">启用</a>' % p["dir"])
            act += ('<a class="btn off" style="margin-left:8px" href="/del?id=%s" '
                    'onclick="return confirm(\'卸载 %s？目录会放进 trash，能捞回\')">卸载</a>'
                    % (esc(p["dir"]), esc(p["id"])))
            rows.append(
                '<div class="row"><div class="t"><b>%s %s</b>'
                '<span class="st">%s</span>'
                '<div class="d">%s</div></div>'
                '<div class="a">%s</div></div>'
                % (dot, esc(p["name"]), st, esc(p["desc"] or p["id"]), act))

        pkgs = []
        if os.path.isdir(K):
            for f in sorted(os.listdir(K)):
                if f.endswith((".zip", ".tar.gz", ".tgz")):
                    pkgs.append('<div class="row"><div class="t"><b>&#128230; %s</b>'
                                '<span class="st">待安装包</span></div>'
                                '<div class="a"><a class="btn" href="/add?f=%s">安装</a></div></div>'
                                % (esc(f), esc(f)))
        # ---- 远程商店（从 GitHub 之类拉清单）----
        cur = conf_get("CATALOG_URL")
        rowh = []
        rerr = ""
        if cur:
            items, rerr = remote_catalog()
            if items:
                for it in items:
                    nid = it.get("id", "")
                    if os.path.isdir(os.path.join(P, nid)):
                        act2 = '<span class="st">已安装</span>'
                    else:
                        act2 = '<a class="btn" href="/dl?id=%s">下载安装</a>' % esc(nid)
                    rowh.append('<div class="row"><div class="t"><b>&#127760; %s</b>'
                                '<span class="st">v%s</span><div class="d">%s</div></div>'
                                '<div class="a">%s</div></div>'
                                % (esc(it.get("name", nid)), esc(it.get("version", "")),
                                   esc(it.get("desc", "")), act2))
        remote_html = ('<div class="wrap"><div class="card"><div class="row"><div class="t"><b>远程商店</b>'
                       '<div class="d">%s</div></div></div>%s'
                       '<form action="/saveurl" method="get" style="padding:12px;display:flex;gap:8px">'
                       '<input name="u" value="%s" placeholder="https://raw.githubusercontent.com/.../catalog.json" '
                       'style="flex:1;padding:8px;border:1px solid #ddd;border-radius:8px;font-size:13px">'
                       '<button type="submit">保存地址</button></form></div></div>'
                       % (esc(rerr or "填一个清单地址，就能在车机上直接点安装，不用从电脑传包"),
                          "".join(rowh), esc(cur)))

        body = """<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>车机插件商店</title>
<style>
body{font-family:-apple-system,"PingFang SC",sans-serif;margin:0;background:#f2f4f7;color:#222}
.hd{background:linear-gradient(135deg,#185a9d,#2a8fd4);color:#fff;padding:18px 16px}
.hd b{font-size:19px}.hd div{font-size:13px;opacity:.9;margin-top:5px}
.wrap{padding:12px 14px}
.card{background:#fff;border-radius:12px;padding:6px 4px;box-shadow:0 1px 3px rgba(0,0,0,.06);margin-bottom:14px}
.row{display:flex;align-items:center;justify-content:space-between;padding:12px 12px;border-bottom:1px solid #f0f1f3}
.row:last-child{border-bottom:0}
.t b{font-size:15px}.st{font-size:12px;color:#888;margin-left:8px}
.d{font-size:12px;color:#999;margin-top:3px}
.btn{display:inline-block;background:#185a9d;color:#fff;border-radius:8px;padding:8px 14px;font-size:13px;text-decoration:none}
.btn.off{background:#e8eaee;color:#666}
.msg{margin:0 14px 10px;padding:10px 12px;background:#e8f5e9;color:#1b5e20;border-radius:8px;font-size:13px}
.up{background:#fff;border-radius:12px;padding:14px;margin:0 14px 14px;box-shadow:0 1px 3px rgba(0,0,0,.06)}
.up form{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
input[type=file]{font-size:13px}
button{background:#185a9d;color:#fff;border:0;border-radius:8px;padding:10px 18px;font-size:14px}
.ft{padding:0 16px 20px;color:#999;font-size:12px;line-height:1.7}
</style></head><body>
<div class="hd"><b>车机插件商店</b><div>IDBOSS 框架 · 已装 %d 个插件</div></div>
%s
<div class="wrap"><div class="card">%s</div></div>
%s
%s
<div class="up">
<form method="post" action="/up" enctype="multipart/form-data">
<input type="file" name="f" accept=".zip,.gz,.tgz">
<button type="submit">上传并安装</button>
</form>
<div style="color:#999;font-size:12px;margin-top:8px">插件包格式：解压后要有 manifest.json（跟 BetterMEB 插件一样）</div>
</div>
<div class="ft">
文件管理：<a href="http://%s:8090/">http://%s:8090</a><br>
插件放这里：/data/idboss/plugins　包放这里：/data/idboss/pkgs<br>
命令行：idboss list / start / stop / on / off / logs
</div>
</body></html>""" % (len(pl), ('<div class="msg">%s</div>' % esc(msg)) if msg else "",
                     "".join(rows) or "<div class='row'>还没有插件</div>",
                     ('<div class="wrap"><div class="card">%s</div></div>' % "".join(pkgs)) if pkgs else "",
                     remote_html,
                     self.headers.get("Host", "127.0.0.1").split(":")[0],
                     self.headers.get("Host", "127.0.0.1").split(":")[0])
        self.send_html(body)

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path in ("/", "/index"):
            return self.page()
        if path == "/toggle":
            pid = self.q("id")
            v = self.q("v")
            d = os.path.join(P, pid)
            if os.path.isdir(d):
                if v == "1":
                    write_enabled(d, True)
                    msg = "%s 已启用，20 秒内自动拉起" % pid
                else:
                    write_enabled(d, False)
                    log("禁用 %s" % pid)
                    kill_plugin(pid, d)
                    msg = "%s 已禁用并停掉" % pid
            else:
                msg = "没有这个插件：%s" % pid
            return self.page(msg)
        if path == "/del":
            pid = self.q("id")
            d = os.path.join(P, pid)
            if not os.path.isdir(d):
                return self.page("没有这个插件：%s" % pid)
            where = uninstall(d)
            if not where:
                return self.page("%s 卸载失败，看 %s" % (pid, LOG))
            return self.page("%s 已卸载（原目录备份在 %s）" % (pid, where))
        if path == "/saveurl":
            conf_set("CATALOG_URL", self.q("u").strip())
            return self.page("商店地址已保存")
        if path == "/dl":
            nid = self.q("id")
            items, err = remote_catalog()
            if not items:
                return self.page(err or "商店里没有东西")
            hit = None
            for it in items:
                if it.get("id") == nid:
                    hit = it
                    break
            if not hit:
                return self.page("远程商店里没有 %s" % nid)
            zipurl = hit.get("zip") or hit.get("url") or ""
            if not zipurl.startswith("http"):
                return self.page("%s 没有下载地址" % nid)
            try:
                data = http_get(zipurl, 60)
            except Exception as e:
                return self.page("下载失败：%s" % e)
            makedirs(K)
            dst = os.path.join(K, "%s.zip" % nid)
            with open(dst, "wb") as f:
                f.write(data)
            ok, msg = install_pkg(dst)
            return self.page(msg)
        if path == "/add":
            f = self.q("f")
            full = os.path.join(K, f)
            if os.path.isfile(full):
                ok, m = install_pkg(full)
                return self.page(m)
            return self.page("找不到这个包：%s" % f)
        return self.send_html("<p>没有这个页面</p>", 404)

    def do_POST(self):
        if self.path.split("?", 1)[0] != "/up":
            return self.send_html("<p>不支持</p>", 404)
        ct = self.headers.get("Content-Type", "")
        if "multipart/form-data" not in ct:
            return self.send_html("<p>上传格式不对</p>", 400)
        makedirs(K)
        fs = cgi.FieldStorage(fp=self.rfile, headers=self.headers,
                              environ={"REQUEST_METHOD": "POST", "CONTENT_TYPE": ct})
        saved = None
        for it in (fs.list or []):
            fn = getattr(it, "filename", None)
            if not fn:
                continue
            fn = os.path.basename(fn)
            dst = os.path.join(K, fn)
            try:
                with open(dst, "wb") as out:
                    while True:
                        b = it.file.read(65536)
                        if not b:
                            break
                        out.write(b if isinstance(b, bytes) else b.encode("utf-8"))
                saved = dst
            except Exception as e:
                log("上传失败 %s" % e)
        if not saved:
            return self.page("没收到文件")
        ok, msg = install_pkg(saved)
        return self.page(msg)


def main():
    makedirs(K)
    makedirs(S)
    makedirs(P)
    log("store 启动 端口 %d" % PORT)
    print("store 启动，端口 %d" % PORT)
    HTTPServer(("0.0.0.0", PORT), H).serve_forever()


if __name__ == "__main__":
    main()
