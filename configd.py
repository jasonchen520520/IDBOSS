#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""IDBOSS 配置服务 configd

作用：在车机本地模拟 BetterMEB 的插件配置接口，让按官方契约写的插件
      （N-SPORT 等）能读到配置，而不是一直卡在 Connection refused。

接口（只绑 127.0.0.1，不对局域网暴露）：
  GET  /health
  GET  /api/v1/plugins/<id>/settings        -> {"values": {...}, "revision": N}
  PUT  /api/v1/plugins/<id>/settings        <- {"values": {...}, "revision": N}
  POST /api/v1/plugins/<id>/settings        同 PUT
  GET  /api/v1/plugins/<id>/settings/schema -> 该插件 manifest 里声明的配置项

存储：/data/idboss/config/<id>.json  {"values": {...}, "revision": N}
初始值：取 /data/idboss/plugins/<id>/manifest.json 里 settings 的 default

兼容车机自带的 python2.7；也能在 python3 下跑。
写盘统一用 ASCII 转义（ensure_ascii=True），避开 py2 下 unicode 写文件的坑。
"""

import json
import os
import re
import sys
import tempfile
import time

try:
    from http.server import BaseHTTPRequestHandler, HTTPServer
except ImportError:  # python2
    from BaseHTTPServer import BaseHTTPRequestHandler, HTTPServer

D = "/data/idboss"
CFGDIR = os.path.join(D, "config")
PLGDIR = os.path.join(D, "plugins")
BIND = "127.0.0.1"
PORT = 8080
IDRE = re.compile(r"^[a-z0-9][a-z0-9-]{0,31}$")


def read_json(path, default=None):
    try:
        with open(path) as f:
            return json.load(f)
    except Exception:
        return default


def write_json(path, obj):
    d = os.path.dirname(path)
    if d and not os.path.isdir(d):
        os.makedirs(d)
    fd, tmp = tempfile.mkstemp(dir=d or ".")
    with os.fdopen(fd, "w") as f:
        json.dump(obj, f, ensure_ascii=True, indent=2, sort_keys=True)
        f.write("\n")
    os.rename(tmp, path)


def put_path(obj, path, val):
    cur = obj
    for k in path[:-1]:
        if not isinstance(cur.get(k), dict):
            cur[k] = {}
        cur = cur[k]
    cur[path[-1]] = val


def manifest(pid):
    return read_json(os.path.join(PLGDIR, pid, "manifest.json"), {}) or {}


def default_values(pid):
    man = manifest(pid)
    vals = {}
    for item in man.get("settings") or []:
        if not isinstance(item, dict):
            continue
        key = item.get("key")
        if not key:
            continue
        path = item.get("path") or [key]
        if not isinstance(path, list) or not path:
            path = [key]
        put_path(vals, path, item.get("default"))
    return vals


def state_path(pid):
    return os.path.join(CFGDIR, pid + ".json")


def load_state(pid):
    st = read_json(state_path(pid))
    if not isinstance(st, dict) or "values" not in st:
        st = {"values": default_values(pid), "revision": 1}
        write_json(state_path(pid), st)
    if not isinstance(st.get("values"), dict):
        st["values"] = default_values(pid)
    if not isinstance(st.get("revision"), int):
        st["revision"] = 1
    return st


def merge_values(base, patch):
    for k, v in patch.items():
        if isinstance(v, dict) and isinstance(base.get(k), dict):
            merge_values(base[k], v)
        else:
            base[k] = v
    return base


class Handler(BaseHTTPRequestHandler):
    server_version = "IDBOSS-configd/1.1"
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("[configd] %s %s\n" % (self.address_string(), fmt % args))

    def _send(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _pid(self):
        parts = self.path.split("?")[0].strip("/").split("/")
        if len(parts) >= 4 and parts[0] == "api" and parts[1] == "v1" and parts[2] == "plugins":
            pid = parts[3]
            if IDRE.match(pid):
                return pid
        return None

    def do_GET(self):
        p = self.path.split("?")[0]
        if p in ("/health", "/ping", "/"):
            return self._send(200, {"ok": True, "service": "idboss-configd", "plugins": sorted(os.listdir(PLGDIR)) if os.path.isdir(PLGDIR) else []})
        pid = self._pid()
        if not pid:
            return self._send(404, {"error": "not found"})
        if p.endswith("/settings/schema"):
            return self._send(200, {"settings": manifest(pid).get("settings") or []})
        if p.endswith("/settings"):
            st = load_state(pid)
            return self._send(200, {"plugin": pid, "values": st["values"], "revision": st["revision"], "updated": int(time.time())})
        return self._send(404, {"error": "not found"})

    def _write(self):
        pid = self._pid()
        if not pid or not self.path.split("?")[0].rstrip("/").endswith("/settings"):
            return self._send(404, {"error": "not found"})
        try:
            n = int(self.headers.get("Content-Length") or 0)
            raw = self.rfile.read(n) if n else b"{}"
            body = json.loads(raw.decode("utf-8") if isinstance(raw, bytes) else raw)
        except Exception as e:
            return self._send(400, {"error": "bad json: %s" % e})
        if not isinstance(body, dict):
            return self._send(400, {"error": "body must be json object"})
        incoming = body.get("values")
        if not isinstance(incoming, dict):
            return self._send(400, {"error": "missing values"})
        st = load_state(pid)
        rev = body.get("revision")
        if isinstance(rev, int) and rev != st["revision"]:
            return self._send(409, {"error": "revision conflict", "values": st["values"], "revision": st["revision"]})
        merge_values(st["values"], incoming)
        st["revision"] = st["revision"] + 1
        write_json(state_path(pid), st)
        return self._send(200, {"plugin": pid, "values": st["values"], "revision": st["revision"]})

    def do_PUT(self):
        return self._write()

    def do_POST(self):
        return self._write()


def main():
    if not os.path.isdir(CFGDIR):
        os.makedirs(CFGDIR)
    try:
        httpd = HTTPServer((BIND, PORT), Handler)
    except Exception as e:
        sys.stderr.write("configd 绑定 %s:%d 失败: %s\n" % (BIND, PORT, e))
        sys.stderr.write("多半是端口被原厂进程占了，用 netstat -lnt 查 8080\n")
        return 1
    sys.stderr.write("configd listen %s:%d\n" % (BIND, PORT))
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
