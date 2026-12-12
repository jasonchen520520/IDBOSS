# -*- coding: utf-8 -*-
"""
HUD 歌词条（一行）· 车机端
--------------------------------
手机把"正在播放"的那句歌词推过来，车机画到 AR-HUD 底部一条。

帧格式（资料包第 37 节实证，注入库按矩形重涂）：
  HUDR(4B) + seq(uint32) + count(uint32)
  + 每条矩形：x,y,w,h (int32 ×4) + r,g,b,a (uint8 ×4)

用法：
  python3 hud_lyric.py preview "歌词文本" out.png     # 云上预览，出 PNG
  python3 hud_lyric.py frame   "歌词文本" out.bin     # 出 HUD 帧文件
  python3 hud_lyric.py serve                          # 车机模式：起 8099 收推送
推送协议（手机端）：
  POST http://<车机IP>:8099/lyric   body: {"text":"..."}  或纯文本
"""

from __future__ import print_function
import json
import os
import struct
import sys
import threading

W, H = 1120, 780          # HUD 画布
BAND_Y = 668              # 条带上沿
BAND_H = 96               # 条带高度
FONT_SIZE = 40            # 字号（中文一行约 26 字）
MAX_CHARS = 30            # 超长自动截断，避免溢出
FRAME = "/dev/shm/hud_rect.bin"
SEQ_FILE = "/tmp/hud_lyric.seq"

# 条带底衬（半透明黑，让白字在任何背景上都读得清）。alpha 越低越"透明叠加"
BACK_RGBA = (0, 0, 0, 46)
TEXT_RGBA = (255, 255, 255, 255)

_seq_lock = threading.Lock()


def _next_seq():
    with _seq_lock:
        try:
            n = int(open(SEQ_FILE).read().strip())
        except Exception:
            n = 0
        n = (n + 1) & 0xFFFFFFFF
        try:
            open(SEQ_FILE, "w").write(str(n))
        except Exception:
            pass
        return n


def _mask(text):
    """一行文字的 alpha 位图（PIL 灰度）"""
    from PIL import Image, ImageDraw, ImageFont
    font = None
    for p in ("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
              "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc",
              "/usr/share/fonts/truetype/arphic/uming.ttc"):
        if os.path.exists(p):
            try:
                font = ImageFont.truetype(p, FONT_SIZE)
                break
            except Exception:
                continue
    if font is None:
        font = ImageFont.load_default()
    img = Image.new("L", (W, BAND_H), 0)
    d = ImageDraw.Draw(img)
    t = text[:MAX_CHARS]
    try:
        tw = d.textlength(t, font=font)
    except Exception:
        tw = len(t) * FONT_SIZE
    x = max(8, int((W - tw) / 2))
    ty = int((BAND_H - FONT_SIZE) / 2) - 6
    # 细描边：4 向 1px，只压亮背景，不糊字形
    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        d.text((x + dx, ty + dy), t, font=font, fill=60)
    d.text((x, ty), t, font=font, fill=255)
    return img


def _rects_from_mask(mask, y0, color, alpha_of):
    """位图 -> 矩形列表；相邻行同段纵向合并，减少矩形数"""
    px = mask.load()
    w, h = mask.size
    rects = []
    prev = []   # 上一步的 [(x, w, start_y)] 段
    for y in range(h):
        segs = []
        x = 0
        while x < w:
            if px[x, y] > 40:
                s = x
                while x < w and px[x, y] > 40:
                    x += 1
                segs.append([s, x - s, 1])
            else:
                x += 1
        # 与上一行同 (x,w) 的段合并
        if prev:
            merged = []
            pidx = {}
            for p in prev:
                pidx[(p[0], p[1])] = p
            for s in segs:
                k = (s[0], s[1])
                if k in pidx:
                    pidx[k][2] += 1
                else:
                    merged.append(s)
            rects.extend([r for r in prev if r[2] > 1 and (r[0], r[1]) not in [(m[0], m[1]) for m in merged]])
            segs = merged + [r for r in prev if (r[0], r[1]) not in [(m[0], m[1]) for m in merged]]
            prev = segs
        else:
            prev = segs
    if prev:
        rects.extend(prev)
    # 再次按 (x,w) 纵向合并同段
    out = []
    for s in rects:
        ww = s[1]
        if ww <= 0:
            continue
        col = px[s[0], 0] if False else 255
        a = alpha_of(s[0] + ww // 2, y0)
        out.append((s[0], y0 + 0, ww, s[2], color[0], color[1], color[2], a))
    return out


def _scanline_rects(mask, y0, color, y_base=0):
    """逐行扫描 + 相邻同段纵向合并（稳定版）"""
    px = mask.load()
    w, h = mask.size
    rows = []
    for y in range(h):
        segs = []
        x = 0
        while x < w:
            if px[x, y] > 40:
                s = x
                while x < w and px[x, y] > 40:
                    x += 1
                segs.append((s, x - s))
            else:
                x += 1
        rows.append(segs)

    # 每个 (x,w) 段跟踪起始行和连续长度
    open_rects = {}   # (x,w) -> [start_y, height]
    out = []
    for y in range(h):
        cur = set(rows[y])
        # 关闭不再出现的
        for k in list(open_rects.keys()):
            if k not in cur:
                sy, hh = open_rects.pop(k)
                out.append((k[0], y0 + sy, k[1], hh))
        for k in cur:
            if k in open_rects:
                open_rects[k][1] += 1
            else:
                open_rects[k] = [y, 1]
    for k, v in open_rects.items():
        out.append((k[0], y0 + v[0], k[1], v[1]))
    return [(r[0], r[1], r[2], r[3], color[0], color[1], color[2], 255) for r in out if r[2] > 0 and r[3] > 0]


def build_frame(text):
    """生成 HUD 帧字节"""
    m = _mask(text)
    rects = []
    # 1) 条带底衬
    rects.append((0, BAND_Y, W, BAND_H)) 
    # 2) 文字
    txt = _scanline_rects(m, BAND_Y, (255, 255, 255))
    payload = b"HUDR" + struct.pack("<II", _next_seq(), len(rects) + len(txt))
    for r in rects:
        payload += struct.pack("<iiii", r[0], r[1], r[2], r[3])
        payload += struct.pack("<BBBB", BACK_RGBA[0], BACK_RGBA[1], BACK_RGBA[2], BACK_RGBA[3])
    for r in txt:
        payload += struct.pack("<iiii", r[0], r[1], r[2], r[3])
        payload += struct.pack("<BBBB", r[4], r[5], r[6], r[7])
    return payload, len(rects) + len(txt)


def write_frame(text, path=FRAME):
    data, n = build_frame(text)
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.rename(tmp, path)
    return n, len(data)


def preview(text, out_png):
    """把帧画成 PNG，模拟 HUD 上看到的样子（供云上验证）"""
    from PIL import Image, ImageDraw
    data, n = build_frame(text)
    # 背景：夜间路面（渐变 + 车道线 + 车速），用来检查"叠加"后底色透不透
    bg = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    d0 = ImageDraw.Draw(bg)
    for y in range(H):
        k = y * 1.0 / H
        d0.line([(0, y), (W, y)], fill=(int(10 + 16 * k), int(13 + 19 * k), int(20 + 34 * k), 255))
    d0.polygon([(430, 780), (520, 470), (600, 470), (760, 780)], fill=(44, 46, 52, 255))
    d0.line([(60, 470), (520, 470)], fill=(150, 210, 255, 255), width=4)
    d0.line([(600, 470), (1060, 470)], fill=(150, 210, 255, 255), width=4)
    d0.text((80, 495), "104", fill=(255, 255, 255, 255))

    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dl = ImageDraw.Draw(layer)
    off = 12
    seq, cnt = struct.unpack("<II", data[4:12])
    for i in range(cnt):
        x, y, ww, hh = struct.unpack("<iiii", data[off:off + 16]); off += 16
        r, g, b, a = struct.unpack("<BBBB", data[off:off + 4]); off += 4
        dl.rectangle([x, y, x + ww - 1, y + hh - 1], fill=(r, g, b, a))
    out = Image.alpha_composite(bg, layer).convert("RGB")
    out.save(out_png)
    return n, len(data)


def serve(port=8099):
    try:
        from http.server import BaseHTTPRequestHandler, HTTPServer
    except ImportError:
        from BaseHTTPServer import BaseHTTPRequestHandler, HTTPServer

    class H(BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def do_POST(self):
            ln = int(self.headers.get("Content-Length") or 0)
            raw = self.rfile.read(ln)
            text = ""
            try:
                d = json.loads(raw.decode("utf-8", "ignore"))
                text = d.get("text") or d.get("lyric") or ""
            except Exception:
                text = raw.decode("utf-8", "ignore").strip()
            if not text:
                self.send_response(400); self.end_headers(); self.wfile.write(b"empty"); return
            try:
                n, size = write_frame(text)
                body = ("ok %d rects %d bytes" % (n, size)).encode()
                code = 200
            except Exception as e:
                body = ("err %s" % e).encode()
                code = 500
            self.send_response(code)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            body = b"hud lyric: POST /lyric {\"text\":\"...\"}"
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    print("hud_lyric serve :%d -> %s" % (port, FRAME))
    HTTPServer(("0.0.0.0", port), H).serve_forever()


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "serve"
    if cmd == "preview":
        n, size = preview(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "preview.png")
        print("rects=%d bytes=%d" % (n, size))
    elif cmd == "frame":
        n, size = write_frame(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "hud_rect.bin")
        print("rects=%d bytes=%d" % (n, size))
    else:
        serve(int(sys.argv[2]) if len(sys.argv) > 2 else 8099)
