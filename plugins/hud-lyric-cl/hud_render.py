# -*- coding: utf-8 -*-
"""
HUD 三件套渲染库：歌词 / 红绿灯 / 盲区示意 + 全帧位图通道
画布 1120×780（诊断包 31-displays.json 实测：name=hud, 1120×780, internalIdentifier 2018）

两种帧格式，注入库按哪种读就发哪种：
  A) 矩形帧  HUDR + seq + count + [x,y,w,h,r,g,b,a]×count
  B) 位图帧  HUDF + seq + w,h,flags + RGBA 原始像素（给 360/地图用，需注入库支持纹理）
"""
from __future__ import print_function
import struct

W, H = 1120, 780
FONT_CANDIDATES = (
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Medium.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc",
    "/usr/share/fonts/truetype/arphic/uming.ttc",
    # Windows 本机自测兜底（车上路径不存在自动跳过，无影响）
    "C:/Windows/Fonts/msyh.ttc",
    "C:/Windows/Fonts/msyhbd.ttc",
    "C:/Windows/Fonts/simhei.ttf",
)

# 版式（三块互不重叠，已在图上核对过）
LYRIC_MAIN_Y = 700    # 当前句
LYRIC_SUB_Y = 650     # 下一句
LIGHT_CX, LIGHT_CY, LIGHT_R = 1000, 405, 40
BLIND_BOX = (760, 470, 1090, 700)


_FONT_CACHE = {}


def _font(size):
    if size in _FONT_CACHE:
        return _FONT_CACHE[size]
    from PIL import ImageFont
    for p in FONT_CANDIDATES:
        try:
            f = ImageFont.truetype(p, size)
            _FONT_CACHE[size] = f
            return f
        except Exception:
            continue
    f = ImageFont.load_default()
    _FONT_CACHE[size] = f
    return f


def _mask_line(text, size, band_h, max_chars=28):
    from PIL import Image, ImageDraw
    f = _font(size)
    img = Image.new("L", (W, band_h), 0)
    d = ImageDraw.Draw(img)
    t = (text or "")[:max_chars]
    try:
        tw = d.textlength(t, font=f)
    except Exception:
        tw = len(t) * size
    x = max(8, int((W - tw) / 2))
    ty = int((band_h - size) / 2) - 4
    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        d.text((x + dx, ty + dy), t, font=f, fill=45)
    d.text((x, ty), t, font=f, fill=255)
    return img


def _mask_from_pil(img):
    return img.convert("L")


def _scan(mask, y0, alpha=255):
    """灰度位图 -> 矩形（逐行扫描 + 相邻同段纵向合并）"""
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
            elif px[x, y] > 8 and alpha >= 160:
                # 半透明边缘也算（避免字形缺边）
                s = x
                while x < w and px[x, y] > 8:
                    x += 1
                segs.append((s, x - s))
            else:
                x += 1
        rows.append(segs)
    openr = {}
    out = []
    for y in range(h):
        cur = set(rows[y])
        for k in list(openr.keys()):
            if k not in cur:
                sy, hh = openr.pop(k)
                out.append((k[0], y0 + sy, k[1], hh))
        for k in cur:
            if k in openr:
                openr[k][1] += 1
            else:
                openr[k] = [y, 1]
    for k, v in openr.items():
        out.append((k[0], y0 + v[0], k[1], v[1]))
    return [r for r in out if r[2] > 0 and r[3] > 0]


def lyric(text, nxt=""):
    """两行歌词：主句亮、下句淡（纯字块，不铺黑底）"""
    out = []
    white = (255, 255, 255)
    if nxt:
        for (x, y, w, h) in _scan(_mask_line(nxt, 32, 48), LYRIC_SUB_Y, 165):
            out.append((x, y, w, h, white, 165))
        main_y = LYRIC_MAIN_Y
    else:
        main_y = LYRIC_MAIN_Y + 10
    for (x, y, w, h) in _scan(_mask_line(text, 42, 60), main_y, 255):
        out.append((x, y, w, h, white, 255))
    return out


def lyric_bitmap(text, nxt=""):
    """整帧位图歌词（HUDF 通道，pack_bitmap 写出）：真字抗锯齿、大字号，
    远看清晰不糊。主行亮白、下一句淡；四周深色阴影衬托路面。
    返回 1120×780 RGBA 整帧图。"""
    from PIL import Image, ImageDraw
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    main = _font(68)
    sub = _font(44)

    def draw_line(s, y, f, alpha):
        tw = d.textlength(s, font=f)
        x = (W - tw) / 2
        for dx, dy in ((2, 2), (-2, 2), (2, -2), (-2, -2)):
            d.text((x + dx, y + dy), s, font=f, fill=(0, 0, 0, int(alpha * 0.6)))
        d.text((x, y), s, font=f, fill=(255, 255, 255, alpha))

    if nxt:
        draw_line(nxt, 596, sub, 170)
    draw_line(text, 672, main, 255)
    return im


def compose_light(im, light_im):
    """把红绿灯位图贴到整帧右上角（LIGHT_CX,LIGHT_CY 为圆心）。"""
    from PIL import Image
    out = im.copy()
    x = LIGHT_CX - light_im.size[0] // 2
    y = LIGHT_CY - light_im.size[1] // 2
    out.alpha_composite(light_im, (x, y))
    return out


def traffic_light(color="red", sec=0):
    """右上角圆点 + 两位秒数，返回带颜色的矩形（圆底红/绿，数字白，后画的覆盖先画的）"""
    from PIL import Image, ImageDraw
    r = LIGHT_R
    size = 2 * r + 4
    rgb = {"red": (200, 40, 40), "green": (40, 190, 80), "yellow": (230, 180, 30)}.get(color, (120, 120, 120))
    ball = Image.new("L", (size, size), 0)
    db = ImageDraw.Draw(ball)
    db.ellipse([2, 2, size - 3, size - 3], fill=255)
    f = _font(30)
    s = str(min(99, max(0, int(sec))))
    num = Image.new("L", (size, size), 0)
    dn = ImageDraw.Draw(num)
    tw = dn.textlength(s, font=f)
    dn.text(((size - tw) / 2, r - 10), s, font=f, fill=255)

    x0 = LIGHT_CX - size // 2
    y0 = LIGHT_CY - size // 2
    out = []
    for (x, y, w, h) in _scan(ball, y0):
        out.append((x + x0, y, w, h, rgb, 235))
    for (x, y, w, h) in _scan(num, y0):
        out.append((x + x0, y, w, h, (255, 255, 255), 250))
    return out


def light_bitmap(color="red", sec=0):
    """红绿灯整块 RGBA（更干净：圆底 + 白字），配合 HUDF 位图通道"""
    from PIL import Image, ImageDraw
    r = LIGHT_R
    size = 2 * r + 4
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    rgb = {"red": (200, 40, 40, 235), "green": (40, 190, 80, 235), "yellow": (230, 180, 30, 235)}.get(color, (120, 120, 120, 235))
    d.ellipse([2, 2, size - 2, size - 2], fill=rgb, outline=(255, 255, 255, 200), width=2)
    f = _font(30)
    s = str(min(99, max(0, int(sec))))
    tw = d.textlength(s, font=f)
    d.text(((size - tw) / 2, r - 10), s, font=f, fill=(255, 255, 255, 255))
    return im


def blind_box(distance_m=0.0, side="left", bars=9):
    """盲区示意：框 + 距离档条 + 距离数字（不是摄像头画面）"""
    from PIL import Image, ImageDraw
    x0, y0, x1, y1 = BLIND_BOX
    im = Image.new("RGBA", (x1 - x0 + 1, y1 - y0 + 1), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, x1 - x0 - 1, y1 - y0 - 1], fill=(8, 10, 14, 220), outline=(120, 200, 255, 200), width=2)
    d.text((10, 6), ("LEFT" if side == "left" else "RIGHT") + " BLIND", font=_font(16), fill=(180, 220, 255, 255))
    # 档条
    lit = min(bars, max(0, int(bars - distance_m * bars / 5.0)))
    for i in range(bars):
        c = (60, 200, 90, 235) if i < 5 else ((240, 190, 40, 235) if i < 7 else (230, 60, 60, 235))
        if i >= lit:
            c = (c[0], c[1], c[2], 60)
        bw = int((x1 - x0 - 24) / bars) - 4
        d.rectangle([12 + i * (bw + 4), y1 - y0 - 44, 12 + i * (bw + 4) + bw, y1 - y0 - 16], fill=c)
    d.text((12, y1 - y0 - 78), "%.1fm" % distance_m, font=_font(26), fill=(255, 255, 255, 255))
    # 一辆车的剪影（纯色块）
    d.rectangle([x1 - x0 - 120, 40, x1 - x0 - 30, 130], fill=(90, 96, 110, 255))
    d.rectangle([x1 - x0 - 112, 52, x1 - x0 - 84, 118], fill=(140, 150, 170, 255))
    return im


def pack_rects(rects, seq=0, flip=True):
    """HUDR 帧。注意：HUD 画布是 GL 坐标、原点在左下（实车注入库用 glScissor），
    我们按上到下排版，所以出帧时统一翻转 y = 780 - (y+h)。"""
    body = b""
    for r in rects:
        x, y, w, h, col, a = r
        if flip:
            y = H - (y + h)
        body += struct.pack("<iiii", x, y, w, h) + struct.pack("<BBBB", col[0], col[1], col[2], a)
    return b"HUDR" + struct.pack("<II", seq, len(rects)) + body


def pack_bitmap(img_rgba, seq=0):
    """整帧位图 -> HUD1（实车注入库 hud_inject.so 已支持这条通道）
    头 20 字节: magic "HUD1" + seq + w + h + stride；后面 RGBA8888 像素（0x1908/0x1401）。
    写 /dev/shm/hud_frame.bin，so 会当纹理贴满屏（GLES2）或走 GLES1 兜底。"""
    w, h = img_rgba.size
    raw = img_rgba.convert("RGBA").tobytes()
    stride = w * 4
    return b"HUD1" + struct.pack("<IIII", seq, w, h, stride) + raw
