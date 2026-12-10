# -*- coding: utf-8 -*-
# ==========================================================
# 文件管理（网页版）—— 车机上的文件管理 APP
# 手机/电脑浏览器打开 http://<车机IP>:8090 就能看文件、下载、上传
#
# 只做三件事：浏览目录 / 下载文件 / 上传文件
# 不做删除、不做改名，避免误操作把系统文件搞坏
# python2.7 / python3 都能跑
# ==========================================================

from __future__ import print_function
import os
import sys
import cgi
import time

try:
    from html import escape as _escape
except ImportError:
    from cgi import escape as _escape

try:
    from http.server import BaseHTTPRequestHandler, HTTPServer
except ImportError:
    from BaseHTTPServer import BaseHTTPRequestHandler, HTTPServer

try:
    from urllib.parse import unquote as _unquote, quote as _quote
except ImportError:
    from urllib import unquote as _unquote, quote as _quote


def makedirs(p):
    try:
        os.makedirs(p)
    except Exception:
        pass

PORT = 8090
START_DIR = "/data"
UPLOAD_DIR = "/data/lge/ssh/upl"
MAX_MB = 200

def esc(s):
    try:
        return _escape(s, quote=True)
    except Exception:
        return _escape(str(s))

def human(n):
    for u in ("B", "K", "M", "G"):
        if n < 1024 or u == "G":
            return ("%.0f" % n) + u if u == "B" else ("%.1f" % n) + u
        n = n / 1024.0
    return str(n)

class H(BaseHTTPRequestHandler):
    server_version = "ID6XFileMan"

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
        if isinstance(body, bytes):
            data = body
        else:
            data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path == "/dl":
            return self.download()
        return self.listing()

    def download(self):
        p = self.q("p")
        if not p or not os.path.isfile(p):
            return self.send_html("<p>文件不存在</p>", 404)
        try:
            size = os.path.getsize(p)
            base = os.path.basename(p)
            try:
                raw = base if isinstance(base, bytes) else base.encode("utf-8")
                safe = raw.decode("utf-8", "ignore").encode("ascii", "ignore").decode("ascii")
            except Exception:
                raw, safe = b"download", "download"
            if not safe or safe in ("", ".", ".."):
                safe = "download.bin"
            disp = 'attachment; filename="%s"; filename*=UTF-8\'\'%s' % (
                safe.replace('"', "_"), _quote(raw))
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(size))
            self.send_header("Content-Disposition", disp)
            self.end_headers()
            with open(p, "rb") as f:
                while True:
                    b = f.read(65536)
                    if not b:
                        break
                    self.wfile.write(b)
        except Exception as e:
            self.log_message("下载失败 %s", e)

    def listing(self):
        d = self.q("p", START_DIR)
        d = d or START_DIR
        if not os.path.isdir(d):
            return self.send_html("<p>目录不存在：%s</p>" % esc(d), 404)
        try:
            names = sorted(os.listdir(d), key=lambda x: x.lower())
        except Exception as e:
            return self.send_html("<p>读不了这个目录：%s</p>" % esc(str(e)), 500)

        parent = os.path.dirname(d) if d not in ("/", "") else ""
        rows = []
        for n in names:
            if n.startswith("."):
                continue
            full = os.path.join(d, n)
            try:
                st = os.stat(full)
                sz = human(st.st_size)
                mt = time.strftime("%Y-%m-%d %H:%M", time.localtime(st.st_mtime))
            except Exception:
                sz, mt = "-", "-"
            if os.path.isdir(full):
                rows.append('<tr><td>&#128193; <a href="/?p=%s">%s</a></td><td>目录</td><td>%s</td></tr>'
                            % (self.urlq(full), esc(n), mt))
            elif os.access(full, os.R_OK):
                rows.append('<tr><td>&#128196; <a href="/dl?p=%s">%s</a></td><td>%s</td><td>%s</td></tr>'
                            % (self.urlq(full), esc(n), sz, mt))
            else:
                rows.append('<tr><td>&#128274; %s</td><td>%s</td><td>%s</td></tr>' % (esc(n), sz, mt))

        crumb = ""
        if parent:
            crumb = '<a href="/?p=%s">&#11014;&#65039; 上一级</a>' % self.urlq(parent)

        body = """<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>车机文件 %s</title>
<style>
body{font-family:-apple-system,"PingFang SC",sans-serif;margin:0;background:#f5f6f8;color:#222}
.hd{background:#185a9d;color:#fff;padding:14px 16px}
.hd b{font-size:17px}
.hd div{font-size:13px;opacity:.85;word-break:break-all;margin-top:4px}
.nav{padding:10px 16px;background:#fff;border-bottom:1px solid #e5e6e8;font-size:14px}
.nav a{color:#185a9d;text-decoration:none;margin-right:14px}
table{width:100%%;border-collapse:collapse;background:#fff}
td{padding:10px 12px;border-bottom:1px solid #eee;font-size:14px}
td:nth-child(2),td:nth-child(3){color:#777;font-size:12px;white-space:nowrap}
a{color:#222;text-decoration:none}
.up{background:#fff;margin-top:12px;padding:14px 16px}
.up form{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
input[type=file]{font-size:13px}
button{background:#185a9d;color:#fff;border:0;border-radius:6px;padding:10px 18px;font-size:14px}
.ft{padding:14px 16px;color:#999;font-size:12px}
</style></head><body>
<div class="hd"><b>车机文件管理</b><div>%s</div></div>
<div class="nav">%s <a href="/?p=/data">/data</a> <a href="/?p=/lge/app_rw">/lge/app_rw</a> <a href="/?p=/vw">/vw</a></div>
<table>%s</table>
<div class="up">
<form method="post" action="/up?p=%s" enctype="multipart/form-data">
<input type="file" name="f" multiple>
<button type="submit">上传到当前目录</button>
</form>
<div style="color:#999;font-size:12px;margin-top:8px">单个文件上限 %d MB；只支持浏览/下载/上传，不提供删除</div>
</div>
<div class="ft">车机文件服务 · 端口 %d</div>
</body></html>""" % (esc(d), esc(d), crumb, "".join(rows), self.urlq(d), MAX_MB, PORT)

        self.send_html(body)

    def urlq(self, s):
        try:
            return _quote(s.encode("utf-8") if not isinstance(s, bytes) else s)
        except Exception:
            return _quote(str(s))

    def do_POST(self):
        path = self.path.split("?", 1)[0]
        if path != "/up":
            return self.send_html("<p>不支持</p>", 404)
        target = self.q("p", UPLOAD_DIR) or UPLOAD_DIR
        makedirs(target)
        ct = self.headers.get("Content-Type", "")
        if "multipart/form-data" not in ct:
            return self.send_html("<p>上传格式不对</p>", 400)
        fs = cgi.FieldStorage(fp=self.rfile, headers=self.headers,
                              environ={"REQUEST_METHOD": "POST",
                                       "CONTENT_TYPE": ct})
        got = []
        items = fs.list or []
        for it in items:
            fn = getattr(it, "filename", None)
            if not fn:
                continue
            fn = os.path.basename(fn)
            dst = os.path.join(target, fn)
            try:
                with open(dst, "wb") as out:
                    while True:
                        b = it.file.read(65536)
                        if not b:
                            break
                        out.write(b if isinstance(b, bytes) else b.encode("utf-8"))
                got.append(fn)
            except Exception as e:
                self.log_message("上传失败 %s", e)
        msg = "已上传：%s" % "、".join(esc(x) for x in got) if got else "没有收到文件"
        self.send_html('<meta http-equiv="refresh" content="2;url=/?p=%s">'
                       '<p style="font-family:sans-serif;padding:20px">%s，正在返回…</p>'
                       % (self.urlq(target), msg))

def main():
    makedirs(UPLOAD_DIR)
    print("fileman 启动，端口 %d，根目录 %s" % (PORT, START_DIR))
    srv = HTTPServer(("0.0.0.0", PORT), H)
    srv.serve_forever()

if __name__ == "__main__":
    main()
