# -*- coding: utf-8 -*-
"""
lyric_core —— 三种连接方式共用的歌词上 HUD 引擎（v2：LRC 时间轴 + 位图通道）
数据源：CarPlay / 蓝牙 / CarLife，各走一个适配器；找不到就 --discover 打印
输出：
  主：/dev/shm/hud_frame.bin（HUDF 整帧位图，真字抗锯齿、大字清晰）
  备：/dev/shm/hud_rect.bin（启动时写空，避免矩形通道压住位图）

同步思路（同车型车友同款效果的路子）：
  车机端点只给 歌名/艺术家/position(播放进度)；
  歌词时间轴 LRC 本地自带，拿 position 当锚点，本地时钟推进换句，漂移校正；
  端点没有 LRC、也没 position 时，退回字段打分兜底。

用法：
  python3 lyric_core.py --src cp            # CarPlay
  python3 lyric_core.py --src bt            # 蓝牙
  python3 lyric_core.py --src cl            # CarLife
  python3 lyric_core.py --src bt --discover 15   # 只读扫 15 秒，看哪个字段在变、position 在哪
  python3 lyric_core.py --src test          # 本机自测（造两句假歌词）
"""
from __future__ import print_function
import json
import os
import re
import sys
import time
import hashlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hud_render as R

try:
    from urllib.request import urlopen
except ImportError:
    from urllib2 import urlopen

try:
    from concurrent.futures import ThreadPoolExecutor, as_completed
    HAVE_POOL = True
except ImportError:
    HAVE_POOL = False

FRAME_BMP = "/dev/shm/hud_frame.bin"
FRAME_RECT = "/dev/shm/hud_rect.bin"
SEQ_FILE = "/tmp/lyric_core.seq"

# ===== 调参 =====
POLL_INTERVAL = 0.35       # 轮询周期
FETCH_TIMEOUT = 0.45       # 单端点超时
KEEPALIVE_INTERVAL = 0.50  # 无变化也保底活写帧
MAX_HISTORY = 12           # 最近句窗口，防回跳
STALE_CLEAR_S = 8.0        # 断流/无新内容 8 秒清屏
POSITION_STALL_S = 3.0     # position 停 3 秒判暂停
SCORE_MIN = 2              # 兜底选句最低分
DRIFT_S = 2.0              # 本地钟与 position 差超过 2 秒重新锚定

# 数据源候选端点：上车不改代码，哪个返回歌词就用哪个
SOURCES = {
    "cp": {
        "label": "CarPlay",
        "urls": ["http://[::1]:49533/smartphoneintegration/playbackItems/"],
    },
    "bt": {
        "label": "蓝牙",
        "urls": [
            "http://[::1]:49252/audiomanagement/globals/",
            "http://[::1]:49533/smartphoneintegration/playbackItems/",
            "http://127.0.0.1:8100/state",
        ],
    },
    "cl": {
        "label": "CarLife",
        "urls": [
            "http://[::1]:49252/audiomanagement/globals/",
            "http://[::1]:49533/smartphoneintegration/playbackItems/",
            "http://[::1]:43600/",
            "http://[::1]:43610/",
        ],
    },
}

# 字段打分黑白名单
BAD_LAST_KEYS = {
    "title", "track", "song", "songname", "name", "artist", "album",
    "station", "radioname", "filename", "file", "path", "url", "id",
    "appname", "packagename", "device", "cover", "coverurl", "image",
}
GOOD_LAST_KEYS = {
    "lyric", "lyrics", "lrc", "text", "line", "currentline",
    "currenttext", "subtitle", "karaoke", "word", "content",
}
POS_KEYS = ("position", "currenttime", "current_time", "progress",
            "elapsed", "playtime", "seek", "duration")
TITLE_KEYS = ("title", "trackname", "songname", "displaytitle")
ARTIST_KEYS = ("artist", "performer", "author", "singer")
BAD_HINTS = ("km/h", "http", "Ent", "ENT_", "volume", "Volume", "%", "id=")

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
LRC_DIRS = ["/tmp/lrc", os.path.join(SCRIPT_DIR, "lrc")]

# all：蓝牙/CarLife/CarPlay 端点全并集，不切源，哪边有数据用哪边
ALL_URLS = []
for _c in SOURCES.values():
    for _u in _c["urls"]:
        if _u not in ALL_URLS:
            ALL_URLS.append(_u)


# ---------- seq / 基础 ----------
def _seq():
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


def _hash(s):
    return hashlib.md5(s.encode("utf-8", "ignore")).hexdigest()[:12]


def _has_cjk(s):
    return any("\u4e00" <= ch <= "\u9fff" for ch in s)


def _walk(obj, path="", out=None):
    if out is None:
        out = []
    if isinstance(obj, dict):
        for k, v in obj.items():
            _walk(v, path + "/" + str(k), out)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            _walk(v, path + "[%d]" % i, out)
    else:
        out.append((path, obj))
    return out


# ---------- 并发抓端点 ----------
def fetch_json(url, timeout=FETCH_TIMEOUT):
    try:
        with urlopen(url, timeout=timeout) as r:
            body = r.read()
        return json.loads(body.decode("utf-8", "ignore"))
    except Exception:
        return None


def fetch_all(urls):
    """并发抓全部端点，单端点超时即弃，不让慢端点拖主循环。"""
    out = {u: None for u in urls}
    if not urls:
        return out
    if not HAVE_POOL:
        for u in urls:
            out[u] = fetch_json(u)
        return out
    ex = ThreadPoolExecutor(max_workers=min(8, len(urls)))
    futs = {ex.submit(fetch_json, u, FETCH_TIMEOUT): u for u in urls}
    try:
        for fut in as_completed(futs, timeout=FETCH_TIMEOUT + 0.2):
            u = futs[fut]
            try:
                out[u] = fut.result()
            except Exception:
                out[u] = None
    except Exception:
        pass
    finally:
        ex.shutdown(wait=False)
    return out


# ---------- 字段打分（兜底选句） ----------
def _score(path, val, history_hashes=None):
    if not isinstance(val, str):
        return 0
    s = val.strip()
    if len(s) < 2 or len(s) > 120:
        return 0
    for b in BAD_HINTS:
        if b in s:
            return 0
    keys = [k.lower() for k in re.split(r"[./\[\]]+", path) if k]
    last = keys[-1] if keys else ""
    if last in BAD_LAST_KEYS:
        return 0
    sc = 1
    if last in GOOD_LAST_KEYS:
        sc += 4
    elif any(k in last for k in ("lyric", "text", "line")):
        sc += 2
    if _has_cjk(s):
        sc += 1
    if s.startswith("[") and "]" in s[:12]:
        sc += 1
    if history_hashes and _hash(s) in history_hashes:
        sc -= 3  # 防回跳：刚唱过的句压分
    return sc


def pick_lyric(data_map, history_hashes=None):
    best = None
    for u, data in data_map.items():
        if not data:
            continue
        for path, val in _walk(data):
            sc = _score(path, val, history_hashes)
            if sc >= SCORE_MIN and (best is None or sc > best[0]):
                best = (sc, val.strip())
    return best[1] if best else None


# ---------- position / 曲目元信息 ----------
def _last_key(path):
    return path.lower().split("/")[-1].split("[")[0]


def extract_position(data_map):
    """返回 (position秒, 来源url)；端点给毫秒就换算。"""
    for u, data in data_map.items():
        if not data:
            continue
        for path, val in _walk(data):
            if _last_key(path) in POS_KEYS and isinstance(val, (int, float)):
                v = float(val)
                if v > 10000:  # 启发式：>10000 多半是毫秒
                    v = v / 1000.0
                return v, u
    return None, None


def extract_meta(data_map):
    title = artist = None
    for u, data in data_map.items():
        if not data:
            continue
        for path, val in _walk(data):
            if not isinstance(val, str):
                continue
            lk = _last_key(path)
            if lk in TITLE_KEYS and not title:
                title = val.strip()
            elif lk in ARTIST_KEYS and not artist:
                artist = val.strip()
    return title, artist


# ---------- 本地 LRC 引擎 ----------
def parse_lrc(txt):
    """解析 [mm:ss.xx] 时间轴，返回 [(秒, 文本)]，按时间排序。"""
    lines = []
    for m in re.finditer(r"\[(\d+):(\d+)(?:[.:](\d+))?\](.*)", txt):
        t = int(m.group(1)) * 60 + int(m.group(2)) + (int(m.group(3) or 0) / 100.0)
        s = m.group(4).strip()
        if s:
            lines.append((t, s))
    return sorted(lines)


def _norm(s):
    return re.sub(r"[\s\W_]+", "", (s or "").lower())


def prepare_lrc_cache():
    """插件自带 lrc/ 目录是持久的，开机拷一份到 /tmp/lrc（/tmp 重启清空）。"""
    src = os.path.join(SCRIPT_DIR, "lrc")
    if not os.path.isdir(src):
        return
    os.makedirs("/tmp/lrc", exist_ok=True)
    for fn in os.listdir(src):
        if fn.lower().endswith(".lrc"):
            try:
                with open(os.path.join(src, fn), "rb") as f:
                    data = f.read()
                with open(os.path.join("/tmp/lrc", fn), "wb") as f:
                    f.write(data)
            except Exception:
                pass


def load_lrc(title, artist=None):
    """按歌名(+艺术家)在本地缓存找 LRC，命中返回解析行表，否则 None。
    蓝牙/CarLife 端点不给歌词文本，全靠本地 LRC + position 推进。"""
    if not title:
        return None
    want = _norm(title)
    want_ar = _norm(artist)
    if not want:
        return None
    best = None
    for d in LRC_DIRS:
        if not os.path.isdir(d):
            continue
        for fn in os.listdir(d):
            if not fn.lower().endswith(".lrc"):
                continue
            try:
                with open(os.path.join(d, fn), "rb") as f:
                    txt = f.read().decode("utf-8", "ignore")
            except Exception:
                continue
            mti = re.search(r"\[ti:([^\]]+)\]", txt)
            mar = re.search(r"\[ar:([^\]]+)\]", txt)
            hit = (mti and want in _norm(mti.group(1))) or want in _norm(fn)
            if not hit:
                continue
            score = 1
            if mar and want_ar and want_ar in _norm(mar.group(1)):
                score += 2
            if best is None or score > best[0]:
                lines = parse_lrc(txt)
                if lines:
                    best = (score, lines)
    return best[1] if best else None


class LrcPlayer(object):
    """本地时钟推进：锚定 position，按时间轴取当前句/下一句。"""

    def __init__(self, lines):
        self.lines = lines
        self.anchor_pos = None
        self.anchor_clock = None
        self.idx = 0

    def anchor(self, pos):
        if pos is None:
            return
        if self.anchor_pos is None:
            self.anchor_pos = pos
            self.anchor_clock = time.time()
            self._seek(pos)
            return
        predicted = self.anchor_pos + (time.time() - self.anchor_clock)
        if abs(pos - predicted) > DRIFT_S:  # 漂移超阈值，重新锚定
            self.anchor_pos = pos
            self.anchor_clock = time.time()
            self._seek(pos)

    def _seek(self, t):
        self.idx = 0
        while self.idx + 1 < len(self.lines) and self.lines[self.idx + 1][0] <= t:
            self.idx += 1

    def current(self):
        if self.anchor_pos is None:
            return "", ""
        t = self.anchor_pos + (time.time() - self.anchor_clock)
        while self.idx + 1 < len(self.lines) and self.lines[self.idx + 1][0] <= t:
            self.idx += 1
        while self.idx > 0 and self.lines[self.idx][0] > t:
            self.idx -= 1
        cur = self.lines[self.idx][1] if self.lines[self.idx][0] <= t else ""
        nxt = self.lines[self.idx + 1][1] if self.idx + 1 < len(self.lines) else ""
        return cur, nxt


# ---------- 状态 ----------
class State(object):
    def __init__(self):
        self.track_key = None
        self.lrc = None
        self.history = []
        self.cur = ""
        self.nxt = ""
        self.last_ok = time.time()
        self.last_frame = 0.0
        self.last_pos = None
        self.pos_stall_since = time.time()

    def on_track(self, title, artist):
        key = (title or "") + "|" + (artist or "")
        if key == self.track_key:
            return
        self.track_key = key
        self.history = []
        self.cur = ""
        self.nxt = ""
        lines = load_lrc(title, artist)
        self.lrc = LrcPlayer(lines) if lines else None
        if self.lrc:
            print("[LRC] 命中本地歌词: %s" % (title or "?"))
        else:
            print("[LRC] 无本地歌词，走字段兜底: %s" % (title or "?"))

    def push_history(self, s):
        h = _hash(s)
        if h in self.history:
            self.history.remove(h)
        self.history.append(h)
        if len(self.history) > MAX_HISTORY:
            self.history.pop(0)

    def anchor_position(self, pos):
        if pos is None:
            return
        if self.last_pos is not None and abs(pos - self.last_pos) < 0.3:
            # position 长时间不动 = 暂停/间奏，不重复锚
            if time.time() - self.pos_stall_since > POSITION_STALL_S:
                pass
        else:
            self.pos_stall_since = time.time()
        self.last_pos = pos
        if self.lrc:
            self.lrc.anchor(pos)


# ---------- 红绿灯倒计时（CarLife/高德导航） ----------
LIGHT_COLOR_KEYS = ("lightcolor", "signalcolor", "light", "trafficlight", "signal")
LIGHT_SEC_KEYS = ("countdown", "remain", "lighttime", "lightseconds", "lightremain", "remainseconds")


def extract_traffic(data_map):
    """从导航数据里找红绿灯颜色 + 倒计时秒数；找不到返回 (None, None)。
    字段名待 probe 确认，这里先按常见键兜底扫。"""
    color = None
    sec = None
    for u, data in data_map.items():
        if not data:
            continue
        for path, val in _walk(data):
            lk = _last_key(path)
            if lk in LIGHT_COLOR_KEYS and isinstance(val, str):
                v = val.lower()
                if "red" in v or "红" in val:
                    color = "red"
                elif "green" in v or "绿" in val:
                    color = "green"
                elif "yellow" in v or "黄" in val:
                    color = "yellow"
            elif lk in LIGHT_SEC_KEYS and isinstance(val, (int, float)):
                sec = int(val)
    return color, sec


# ---------- 出帧 ----------
def write_bitmap(im):
    data = R.pack_bitmap(im, _seq())
    tmp = FRAME_BMP + ".tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.rename(tmp, FRAME_BMP)
    return len(data)


def clear_bitmap():
    im = R.lyric_bitmap("", "")
    write_bitmap(im)


def clear_rect_channel():
    """矩形通道写空帧，避免 so 被矩形内容截胡不贴位图。"""
    data = R.pack_rects([], _seq())
    tmp = FRAME_RECT + ".tmp"
    try:
        with open(tmp, "wb") as f:
            f.write(data)
        os.rename(tmp, FRAME_RECT)
    except Exception:
        pass


# ---------- 主循环 ----------
def run(src, two_line=True):
    cfg = SOURCES.get(src, {"label": "ALL", "urls": ALL_URLS})
    urls = cfg["urls"]
    print("lyric_hud[%s] 起，候选端点 %d 个 -> %s" % (cfg["label"], len(urls), FRAME_BMP))
    prepare_lrc_cache()
    clear_rect_channel()
    st = State()
    while True:
        t0 = time.time()
        data = fetch_all(urls)
        pos, _ = extract_position(data)
        title, artist = extract_meta(data)
        st.on_track(title, artist)
        st.anchor_position(pos)

        cur = nxt = ""
        if st.lrc:
            cur, nxt = st.lrc.current()
        else:
            text = pick_lyric(data, set(st.history))
            if text and text != st.cur:
                st.nxt = st.cur
                st.cur = text
                st.push_history(text)
                st.last_ok = time.time()
            cur, nxt = st.cur, (st.nxt if two_line else "")

        light_color, light_sec = extract_traffic(data)
        if cur or light_color:
            st.last_ok = time.time()
            if time.time() - st.last_frame >= KEEPALIVE_INTERVAL:
                im = R.lyric_bitmap(cur, nxt)
                if light_color:
                    im = R.compose_light(im, R.light_bitmap(light_color, light_sec or 0))
                write_bitmap(im)
                st.last_frame = time.time()
        elif time.time() - st.last_ok > STALE_CLEAR_S:
            clear_bitmap()
            st.cur, st.nxt = "", ""

        time.sleep(max(0.0, POLL_INTERVAL - (time.time() - t0)))


# ---------- 只读扫描 ----------
def discover(src, secs=15):
    cfg = SOURCES.get(src, {"label": "ALL", "urls": ALL_URLS})
    print("扫描 %s 的 %d 个端点，%d 秒。放歌，看哪个字段在变、position 在哪……"
          % (cfg["label"], len(cfg["urls"]), secs))
    seen = {}
    t0 = time.time()
    while time.time() - t0 < secs:
        data = fetch_all(cfg["urls"])
        pos, u = extract_position(data)
        if pos is not None:
            print("  [position=%.2fs @%s]" % (pos, u))
        title, artist = extract_meta(data)
        if title or artist:
            print("  [meta] title=%s artist=%s" % (title, artist))
        for u, d in data.items():
            if not d:
                print("  [无响应] " + u)
                continue
            for path, val in _walk(d):
                if not isinstance(val, str):
                    continue
                v = val.strip()
                if not (2 < len(v) < 60) or not _has_cjk(v):
                    continue
                key = u + path
                if seen.get(key) != v:
                    seen[key] = v
                    print("  %-44s %s" % (path[-44:], v))
        time.sleep(1)
    print("扫描结束：变化的那行是歌词字段；position 行就是进度锚点。")


# ---------- 本机自测 ----------
def selftest():
    cur = "是要问一个明白 还是要装作糊涂"
    nxt = "曾几何时 我们都忘了"
    im = R.lyric_bitmap(cur, nxt)
    n = write_bitmap(im)
    print("test bitmap bytes=%d" % n)
    from PIL import Image, ImageDraw
    bg = Image.new("RGBA", (R.W, R.H), (0, 0, 0, 255))
    d = ImageDraw.Draw(bg)
    d.text((392, 470), "104", font=R._font(54), fill=(255, 255, 255, 255))
    Image.alpha_composite(bg, im).convert("RGB").save("lyric_test.png")
    print("出图 lyric_test.png")


if __name__ == "__main__":
    args = sys.argv[1:]
    src = "cp"
    disc = None
    for i, a in enumerate(args):
        if a == "--src" and i + 1 < len(args):
            src = args[i + 1]
        if a == "--discover":
            disc = int(args[i + 1]) if i + 1 < len(args) else 15
    if src == "test":
        selftest()
    elif disc:
        discover(src, disc)
    else:
        run(src)
