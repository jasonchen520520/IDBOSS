#!/data/idboss/py311/bin/python3
# -*- coding: utf-8 -*-
# Bluetooth media lyric -> HUD (IDBOSS) v8.3
# v8.2：暂停/通话/语音抢麦不再清屏（只有源真 stop 或长暂停才清），恢复播放立即续显示
# 10Hz fast window scan + 2Hz full fallback, wrap-safe, auto resync when timestamp drifts.
# v7.1：真空闲升沿秒认 + 首句直显（最短时间上屏）+ 旧句状态比对，隔夜残留不外漏。
import os, sys, re, time, json, socket, urllib.request

HUD = 'http://127.0.0.1:8100/lyric'
PIDFILE = '/tmp/bt_hud_lyric.pid'
LOGFILE = '/data/local/hud/bt_hud_lyric.log'
SCAN_WIN = 40 * 1024 * 1024   # 全区扫只留末尾 6MB（原来 16MB，每轮 16MB×5 次/秒把车机 IO 拖到 load 50+）
LOOP = 0.05
FULL_EVERY = 0.80      # 全区扫描降到约 1.7 次/秒（原来 5 次/秒，实测 CPU 33%，车机发烫卡顿）；区间用 fast_scan 补
AUDIO_EVERY = 0.35
FAST_BELOW = 256 * 1024
FAST_ABOVE = 1024 * 1024
PUSH_REFRESH = 0.8
MAX_FWD_US = 600000000
STALL_RESYNC = 4.0     # 一句词停 4 秒才重扫（原来 2.5 秒，重扫是双份全区扫，太费）
IDLE_CLEAR = 8.0      # v7.2：切歌空档/暂停状态抖动 3 秒就清会闪，放宽到 8 秒
IDLE_RECLEAR = 60.0   # 空闲期间每 60 秒补清一次，防某次清理失败留残句
STOP_CLEAR = 20.0     # v8.2：音频源真 stopped/idle 持续这么久才清屏（下车/断蓝牙不留残词）
PAUSE_HOLD_CLEAR = 300.0  # v8.2：长暂停 5 分钟才清；通话/语音/手动暂停期间保持当前句不动
STALL_CLEAR = 75.0      # v7.7：一句词念 30 秒以上很常见（慢歌长句实测 40 秒），30 秒就擦会把正在唱的词擦掉
PROBE_EVERY = 0.25    # 待确认时每 0.25 秒轻探一次（原来 1 秒，切歌后空白太久）
PLAY_DEBOUNCE = 2.5   # 蓝牙报播放/暂停必须稳定这么久才认，防状态抖动导致歌词一闪一灭
CONFIRM_LINES = 1     # v7.3：一次真实推进就放行（原来要 2 次，实测开播白等 28~31 秒）
CONFIRM_WINDOW = 20.0  # 两次前进必须在 5 秒内，否则重新计数（单条旧歌词永远过不了门）
TRUST_IDLE = 2.0      # v7.1 真空闲坐实这么久后，一升沿直接认播放（不再等 2.5 秒去抖）
FIRST_VERIFY = 4.0    # v7.3：无状态文件时首句兜底验收 4 秒（正常有状态走 state 比对，不走这条）
TITLE_ONLY_HOLD = 45.0  # v8.3：只扫到曲名/歌词头时最多忍 45 秒，超时才退让显示曲名，避免长期空屏
META_ONLY = [0.0]      # v8.3：只有曲名/文件头的时间起点（模块级，供 lyric_text_ok 用）
STATE_FILE = '/data/local/hud/bt_hud_lyric.state'
# v8.2 排障开关：dry-run 不推屏不改状态，可离线验证暂停/停止判定（生产不设即原样）
DRY = os.environ.get('BT_HUD_DRY') == '1'
FAKE_STATUS = os.environ.get('BT_HUD_FAKE_STATUS', '')
if DRY:
    PIDFILE = '/tmp/bt_hud_lyric_dry.pid'
    LOGFILE = '/data/local/hud/bt_hud_lyric_dry.log'
    STATE_FILE = '/data/local/hud/bt_hud_lyric_dry.state'
# v7.4：作词/作曲/编曲…这些是歌曲元信息，不是歌词，绝不能打到 HUD
META_RE = re.compile(r'^(作词|作曲|编曲人|编曲|制作人|制作|监制|出品|发行|演唱|原唱|词|曲|混音|录音|吉他|贝斯|鼓|和声|弦乐|母带|统筹|企划|策划|校对|翻译|贡献者|滚动歌词|歌词|上传|转码|OP|SP)\s*[:：]')
META_WORDS = ('滚动歌词', '歌词贡献', '贡献者', '本歌词', 'lrc', 'http', '.com', '.cn', '@')  # v8.3：歌词文件尾巴这类整行垃圾
def blk_text(pid, addr, idx):
    # v8.3：按块起点重读第 idx 个字段（1=f1 当前行 2=f2 曲名—歌手）
    try:
        with open('/proc/%d/mem' % pid, 'rb', 0) as f:
            f.seek(addr)
            data = f.read(512)
    except Exception:
        return ''
    j = 0
    for n in range(8):
        if j + 8 > len(data):
            return ''
        if data[j:j+2] != (n + 1).to_bytes(2, 'little') or data[j+2:j+4] != b'\x6a\x00':
            return ''
        ln = data[j+4]
        if j + 5 + ln > len(data):
            return ''
        if n + 1 == idx:
            return data[j+5:j+5+ln].decode('utf-8', 'ignore').strip('\x00 \r\n\t')
        j = j + 5 + ln + 3
    return ''

def f2_has_song_name(pid, addr):
    # v8.4：判断 f2 里有没有「曲名 — 歌手」。只有歌手（实测 f2='YHK Sound'）时返回 False，
    # 这种块无法用曲名比对，必须另做判断。
    t2 = blk_text(pid, addr, 2)
    if not t2:
        return False
    parts = [x.strip() for x in re.split(r'\s*[\u2014\u2013~-]{1,2}\s*', t2) if x.strip()]
    return len(parts) >= 2 and len(parts[0]) >= 2


def need_title_hold(pid, text, addr):
    # v8.4：换歌首块若 f2 只剩歌手名，屏上这块十有八九是曲名（实测 The Next Synth Soundcheck），
    # 不许当歌词推上风挡；等真歌词推进由 new-line 分支接管。
    t = (text or '').strip()
    if not t:
        return False
    if META_RE.match(t) or any(w in t for w in META_WORDS):
        return False
    return not f2_has_song_name(pid, addr)


def lyric_text_ok(pid, addr, text):
    # v8.3 实车采集到的真相：蓝牙堆里每块 f1=当前行、f2=「曲名 — 歌手」。
    # 换歌瞬间 f1 会被填成曲名本身（实测「兄弟抱一下」挂屏 90 秒没歌词），
    # 歌词文件尾巴的「滚动歌词贡献者：xx」也会当歌词推上去。两者都不许上风挡。
    t = (text or '').strip()
    if not t:
        return False
    bad = bool(META_RE.match(t)) or any(w in t for w in META_WORDS)
    if not bad:
        t2 = blk_text(pid, addr, 2)
        if t2:
            name = re.split(r'\s*[—–~-]{1,2}\s*', t2)[0].strip()
            nt = re.sub(r'[\s（）()\[\]【】「」]', '', t)
            nn = re.sub(r'[\s（）()\[\]【】「」]', '', name)
            if len(name) >= 2 and (nt == nn or (len(nt) >= 3 and nn.startswith(nt) and len(nn) - len(nt) <= 6)):
                bad = True
    if bad:
        if not META_ONLY[0]:
            META_ONLY[0] = time.time()
        # v8.5：不再「等 45 秒就放行曲名」——用户明确不要歌名占歌词位，宁可空着
        return False
    META_ONLY[0] = 0.0
    return True


def log(msg):
    try:
        with open(LOGFILE, 'a', encoding='utf-8') as f:
            f.write(time.strftime('%Y-%m-%d %H:%M:%S ') + msg + '\n')
        if os.path.getsize(LOGFILE) > 131072:
            data = open(LOGFILE, 'rb').read()[-32768:]
            open(LOGFILE, 'wb').write(data)
    except Exception:
        pass

def load_state():
    """上一次真正显示的那句（重启/上下电都还在），用来认隔夜缓存补发的旧句。"""
    try:
        d = json.load(open(STATE_FILE, encoding='utf-8'))
        return int(d.get('ts', -1)), str(d.get('sid', '')), str(d.get('title', ''))
    except Exception:
        return -1, '', ''

def save_state(ts, sid, title):
    if DRY:
        return
    try:
        tmp = STATE_FILE + '.tmp'
        with open(tmp, 'w', encoding='utf-8') as f:
            f.write(json.dumps({'ts': ts, 'sid': sid or '', 'title': title or ''}, ensure_ascii=False))
        os.replace(tmp, STATE_FILE)
    except Exception:
        pass

def find_btapp_pid():
    try:
        for p in os.listdir('/proc'):
            if not p.isdigit():
                continue
            try:
                comm = open('/proc/%s/comm' % p, 'rb').read().strip().decode('ascii', 'ignore')
                if comm == 'btapp':
                    return int(p)
            except Exception:
                pass
    except Exception:
        pass
    return None

def heap_region(pid):
    best = None
    try:
        for line in open('/proc/%d/maps' % pid):
            p = line.split()
            if len(p) >= 2 and 'r' in p[1] and 'w' in p[1]:
                try:
                    a, b = [int(x, 16) for x in p[0].split('-')]
                except Exception:
                    continue
                if best is None or (b - a) > (best[1] - best[0]):
                    best = (a, b)
    except Exception:
        pass
    return best

def parse_title(data, i):
    j = i
    fields = {}
    for n in range(8):
        if j + 8 > len(data):
            return None
        if data[j:j+2] != (n + 1).to_bytes(2, 'little') or data[j+2:j+4] != b'\x6a\x00':
            return None
        ln = data[j+4]
        if j + 5 + ln > len(data):
            return None
        fields[n+1] = data[j+5:j+5+ln]
        j = j + 5 + ln + 3
    try:
        title = fields[1].decode('utf-8').strip('\x00 \r\n\t')
        sid = fields.get(8, b'').decode('utf-8', 'ignore')
    except Exception:
        return None
    if not title or len(title) < 2:
        return None
    if 'http://' in title or 'https://' in title:
        return None
    try:
        ts = int.from_bytes(data[i-30:i-26], 'big')
    except Exception:
        ts = 0
    return (ts, title, sid)

def scan_bytes(data, base_ts=-1):
    best = None
    best_key = -1
    pos = 0
    mark = bytes([1, 0, 106, 0])
    n = len(data)
    while True:
        i = data.find(mark, pos)
        if i < 0 or i + 40 >= n:
            break
        pos = i + 1
        if i < 40:
            continue
        r = parse_title(data, i)
        if not r:
            continue
        ts = r[0]
        if base_ts >= 0:
            delta = (ts - base_ts) & 0xffffffff
            if delta == 0 or delta > MAX_FWD_US:
                continue
            key = delta
        else:
            key = ts
        if key > best_key:
            best_key = key
            best = (ts, r[1], r[2], i)
    return best

def read_scan(pid, start, end, base_ts=-1):
    if end <= start:
        return None
    try:
        with open('/proc/%d/mem' % pid, 'rb', 0) as f:
            f.seek(start)
            data = f.read(end - start)
    except Exception:
        return None
    b = scan_bytes(data, base_ts)
    if b:
        return (b[0], b[1], b[2], start + b[3])
    return None

_HINT = [0]      # 上次找到的歌词块地址
_MISS = [0]
_LT = [-1]       # 上一条的 ts
_LX = ['']       # 上一条的文本

def reset_hint():
    """换歌/恢复播放时调用：清掉就近扫的基点，强制走一次全窗扫。"""
    _HINT[0] = 0
    _MISS[0] = 0
    _LT[0] = -1
    _LX[0] = ''

def full_scan(pid, region, base_ts=-1):
    # 只扫全窗：40MB，一次约 0.18s。
    # 不再用「就近 1MB 先扫」——窗口里只剩上一句时会拿旧块当最新，屏上慢半拍/停住。
    a, b = region
    s0 = max(a, b - SCAN_WIN)
    r = read_scan(pid, s0, b, base_ts)
    if r:
        _HINT[0] = r[3]
        _LT[0] = r[0]
        _LX[0] = r[1]
    return r

def fast_scan(pid, region, addr, base_ts=-1):
    a, b = region
    s = max(a, addr - FAST_BELOW)
    e = min(b, addr + FAST_ABOVE)
    return read_scan(pid, s, e, base_ts)

def audio_status():
    # v8.2：返回真实状态串，区分「暂停」与「真停」——通话/语音抢麦时是 paused，不能当作停播擦屏。
    if FAKE_STATUS:
        return FAKE_STATUS
    try:
        with urllib.request.urlopen('http://[::1]:49253/audiomanagement/sources/07944a49-863c-52db-8c01-0995e3b50048', timeout=1.2) as r:
            d = json.loads(r.read().decode('utf-8', 'ignore'))
        st = (d.get('data') or {}).get('playStatus')
        if st:
            return str(st).lower()
        return 'unknown'
    except Exception:
        return 'unknown'

def audio_playing():
    return audio_status() == 'playing'

def push_lyric(text, next_text=''):
    if DRY:
        if not text:
            log('dry-push EMPTY')
        return True
    body = json.dumps({'text': text, 'next': next_text}, ensure_ascii=False).encode('utf-8')
    req = urllib.request.Request(HUD, data=body, headers={'Content-Type': 'application/json'}, method='POST')
    try:
        with urllib.request.urlopen(req, timeout=2) as r:
            r.read()
        return True
    except Exception:
        return False

def main():
    open(PIDFILE, 'w').write(str(os.getpid()))
    now0 = time.time()
    clear_ok = push_lyric('')
    log('bt_hud_lyric v9.1 start (pause-hold+stop-20s+pause-long-300s+keepalive+stall-hold+title-meta+no-bare-title+song-change-clear+refresh-guard+gate-nohold+win40m+fullwin+reset-on-switch) pid=%d clear=%s' % (os.getpid(), clear_ok))
    pid = None
    region = None
    last_map_check = 0.0
    last_addr = None
    last_ts = -1
    last_title = ''
    last_sid = ''
    last_meta_ts = -1
    last_f2 = ''
    last_f2chk = 0.0
    last_post = 0.0
    last_change = 0.0
    last_full = 0.0
    last_audio = 0.0
    last_resync = 0.0
    playing = False
    idle_trust = True      # v7.1：空闲已坐实，一升沿就是真实开播
    last_err_log = 0.0
    idle_since = 0.0
    stop_since = 0.0
    last_clear = now0
    last_clear_try = now0
    last_progress = now0
    stall_nagged = True
    confirm_count = 0
    last_probe = now0
    pending = None
    pending_since = 0.0
    first_shown = 0.0
    first_mark = 0.0

    while True:
        now = time.time()
        if pid is None or not os.path.exists('/proc/%d' % pid) or now - last_map_check > 10:
            last_map_check = now
            newpid = find_btapp_pid()
            if newpid is None:
                if pid is not None or not clear_ok:
                    if push_lyric(''):
                        clear_ok = True
                        last_clear = now
                pid = None; region = None; last_addr = None
                last_ts = -1; last_title = ''; last_sid = ''
                stall_nagged = True; confirm_count = 0
            elif newpid != pid or region is None:
                pid = newpid
                region = heap_region(pid)
                last_addr = None; last_ts = -1; last_title = ''; last_sid = ''
                last_change = now
                # btapp 换代/重启：清掉旧词，把当前堆里的最新一条当基线，不把历史歌词当新词
                base = None
                if region:
                    base = full_scan(pid, region, -1)
                if base:
                    last_ts = base[0]; last_addr = base[3]
                okc = push_lyric('')
                clear_ok = okc; last_clear = now; last_clear_try = now
                stall_nagged = True; confirm_count = 0
                last_progress = now; last_probe = now
                log('btapp pid=%s region=%s clear=%s' % (pid, ('%x-%x' % region) if region else 'none', okc))

        if now - last_audio >= AUDIO_EVERY:
            last_audio = now
            p = audio_playing()
            if p != playing:
                if p != pending:
                    pending = p; pending_since = now
                # v6.9 抖动去抖：车机报的蓝牙播放状态会在播放/暂停之间反复跳（实测 5 分钟 16 次），
                # 原来一变就清屏进闸门，于是歌词一闪一灭、每抖一次空白 5~15 秒。改成：
                #   1) 抖回播放、且 3 秒内刚有正常推进 → 直接认播放，保留当前这句词
                #   2) 其余情况必须连续稳定 PLAY_DEBOUNCE 秒才生效
                # v7.1 再补一条：已经坐实空闲 TRUST_IDLE 秒（真没在放）时，一升沿就是真实开播，
                # 不再白等 2.5 秒去抖 —— 上车连蓝牙、点播放，歌词第一时间就上来。
                fast_back = p and (not stall_nagged) and (now - last_progress <= 3.0)
                trust_up = bool(p) and idle_trust
                if fast_back:
                    playing = True; pending = None; idle_since = 0.0
                    log('mediaBTAudio playing=True (抖动恢复，保留当前词)')
                elif trust_up or (pending is not None and now - pending_since >= PLAY_DEBOUNCE):
                    pending = None
                    playing = p
                    log('mediaBTAudio playing=%s%s' % (p, ' (空闲升沿秒认)' if (p and trust_up) else ''))
                    if playing:
                        last_addr = None; last_full = 0; last_change = now
                        idle_since = 0.0
                        idle_trust = False
                        last_title = ''; last_sid = ''
                        base = None
                        if pid and region:
                            base = full_scan(pid, region, -1)
                        if base:
                            last_ts = base[0]; last_addr = base[3]
                        else:
                            last_ts = -1
                        last_progress = now
                        last_probe = now
                        first_shown = 0.0
                        # v7.1 首句直显：扫到的最新一句，只要不是「上次已经显示过的那句」，立刻上屏。
                        # 隔夜缓存随蓝牙补发的旧句与上次显示的一致，才判定为残留、清屏进闸门；
                        # 直显后 FIRST_VERIFY 秒内时间戳没前进，也同样撤下来（兜底）。
                        st_ts, st_sid, st_title = load_state()
                        try:
                            st_age = time.time() - os.path.getmtime(STATE_FILE)
                        except Exception:
                            st_age = 99999.0
                        # v8.0：state 里存的就是「上次真正显示的那句」。只有它超过 10 分钟没更新（跨夜/长期没听）
                        # 才算隔夜残留；几分钟内写的就是当前正在唱的这句，必须立刻上屏，
                        # 否则一行词停住时要白等下一句才出字（实测空屏 30 秒以上）。
                        stale = bool(base) and st_ts >= 0 and base[0] == st_ts and (not st_sid or base[2] == st_sid) and st_age > 600.0
                        if base and not stale and (not lyric_text_ok(pid, base[3], base[1])):
                            # v8.3：扫到的是曲名或歌词文件头，不是正在唱的歌词，绝不挂上风挡
                            last_ts = base[0]; last_addr = base[3]
                            last_title = ''; last_sid = ''
                            stall_nagged = True; confirm_count = 0
                            okc0 = push_lyric('')
                            clear_ok = okc0; last_clear = now; last_clear_try = now
                            log('title-meta skip id=%s' % base[2])
                        elif base and not stale:
                            last_ts = base[0]; last_addr = base[3]
                            last_title = base[1]; last_sid = base[2]
                            stall_nagged = False
                            confirm_count = 0
                            if need_title_hold(pid, base[1], base[3]):
                                okc0 = push_lyric('')
                                clear_ok = okc0; last_clear = now; last_clear_try = now
                                last_title = ''; last_sid = ''
                                log('title-hold id=%s clear=%s' % (base[2], okc0))
                            elif push_lyric(base[1]):
                                last_post = now; clear_ok = False
                                save_state(base[0], base[2], base[1])
                                # 有上次状态可比对（st_ts>=0）就信首句直显，不再 4 秒后撤，
                                # 免把慢歌的前奏句判成旧句导致一灭一亮；没有状态才留兜底验收
                                if st_ts < 0:
                                    first_shown = now
                                    first_mark = now
                            else:
                                clear_ok = False
                            reset_hint()
                            log('live-first id=%s clear=%s' % (base[2], not clear_ok))
                        else:
                            # v7.3：旧句一律不上屏（v7.2 让它先上屏，结果切歌/开播时把上一首的词挂在风挡上，
                            # 被实车抓到）。这里直接清屏进闸门，闸门只等 1 次真实推进就放行，照样秒出词。
                            stall_nagged = True
                            confirm_count = 0
                            okc = push_lyric('')
                            clear_ok = okc; last_clear = now; last_clear_try = now
                            log('base ts set, wait for real progress clear=%s%s' % (okc, ' (旧句,进闸门)' if stale else ''))
                    else:
                        idle_since = now
                        # v8.2：只有源真停才退回闸门；暂停（通话/语音/手动）保留当前词，恢复即续显示
                        _st = audio_status()
                        if _st in ('stopped', 'idle', 'disconnected'):
                            stall_nagged = True
                            confirm_count = 0
                        first_shown = 0.0

        # v8.5 换歌即清：f2（「曲名 — 歌手」）变了就是换歌。上一首的残句/残歌名不许继续挂在
        # 风挡上（实测换到没有逐句歌词的曲子时，上一句会一直挂着不消失），立刻清屏退回闸门等新词。
        if pid and last_addr is not None and now - last_f2chk >= 0.5:
            last_f2chk = now
            _f2 = blk_text(pid, last_addr, 2)
            if _f2 and last_f2 and _f2 != last_f2 and last_title:
                okc = push_lyric('')
                if okc:
                    clear_ok = True
                last_clear = now; last_clear_try = now
                last_title = ''; last_sid = ''
                last_ts = -1; last_addr = None
                stall_nagged = True; confirm_count = 0
                first_shown = 0.0
                last_change = now
                last_progress = now
                reset_hint()
                log('song-change clear ok=%s' % okc)
            if _f2:
                last_f2 = _f2
        # v6.8：待确认/假播放期间只做探测，HUD 一直保持空白。
        # 隔夜手机播放器随蓝牙连接补发一条旧歌词时：只有 1 次前进、后续 5 秒内没有第二句，永远不放行。
        # 真的在放歌：歌词时间戳会连续 1~4 秒推进，连续 2 次后才开始显示，且只显示新推进的当前句。
        if playing and pid and region and stall_nagged:
            if not clear_ok and now - last_clear_try >= 0.5:
                last_clear_try = now
                okc = push_lyric('')
                if okc:
                    clear_ok = True; last_clear = now
            if now - last_probe >= PROBE_EVERY:
                last_probe = now
                pr = full_scan(pid, region, last_ts)
                if pr and pr[0] != last_ts:
                    last_ts = pr[0]; last_addr = pr[3]
                    # v8.6：元信息（作曲/作词/滚动歌词贡献者…）绝不进 last_title，
                    # 否则下面的心跳续刷会把它重新推上风挡（实测 10:43 「作曲：黄家驹」漏屏）。
                    if pr[1] and (not META_RE.match(pr[1])) and (not any(w in pr[1] for w in META_WORDS)):
                        last_title = pr[1]
                    else:
                        last_title = ''
                    last_sid = pr[2]
                    if confirm_count and now - last_progress > CONFIRM_WINDOW:
                        confirm_count = 0
                    confirm_count += 1
                    last_progress = now
                    if confirm_count >= CONFIRM_LINES:
                        if (not lyric_text_ok(pid, pr[3], pr[1])):
                            # v8.5：闸门放行同样要过曲名/元信息关（原来这里直接推，歌名会漏上风挡）
                            okc = push_lyric('')
                            if okc:
                                clear_ok = True; last_clear = now
                            confirm_count = 0
                            last_change = now
                            last_progress = now
                            last_title = ''; last_sid = ''
                            log('gate-hold-title id=%s' % pr[2])
                        else:
                            stall_nagged = False
                            last_change = now
                            confirm_count = 0
                            first_shown = 0.0
                            if push_lyric(pr[1]):
                                last_post = now; clear_ok = False
                                save_state(pr[0], pr[2], pr[1])
                            else:
                                clear_ok = False
                            log('live-on id=%s' % pr[2])
                    else:
                        okc = push_lyric('')
                        if okc:
                            clear_ok = True; last_clear = now
                        log('gate-advance n=%d id=%s' % (confirm_count, pr[2]))
                elif confirm_count and now - last_progress > CONFIRM_WINDOW:
                    confirm_count = 0
                    log('gate-reset no-progress')
                elif last_clear > 0 and now - last_clear >= 4.0:
                    # v8.0 闸门兜底：进闸门后 4 秒还没有任何新句推进，而且 state 是新鲜的
                    # （几分钟内刚写过）——说明刚才真在放歌，当前扫到的这句就是正在唱的词，
                    # 直接上屏，不再白等下一句（实测启动后空等 14 秒才出词）。
                    # 隔夜残留场景 state 很旧，不会走到这里，不会把昨天的词挂上去。
                    try:
                        st_age2 = time.time() - os.path.getmtime(STATE_FILE)
                    except Exception:
                        st_age2 = 99999.0
                    pr2 = full_scan(pid, region, -1)
                    if pr2 and pr2[1] and (not META_RE.match(pr2[1])) and st_age2 <= 600.0 and lyric_text_ok(pid, pr2[3], pr2[1]) and (not need_title_hold(pid, pr2[1], pr2[3])):
                        last_ts = pr2[0]; last_addr = pr2[3]
                        last_title = pr2[1]; last_sid = pr2[2]
                        stall_nagged = False; last_change = now
                        confirm_count = 0; last_progress = now; first_shown = 0.0
                        if push_lyric(pr2[1]):
                            last_post = now; clear_ok = False
                            save_state(pr2[0], pr2[2], pr2[1])
                        log('gate-direct id=%s age=%.0f' % (pr2[2], st_age2))
        if playing and pid and region and (not stall_nagged):
            if last_addr is None or now - last_full >= FULL_EVERY:
                best = full_scan(pid, region, last_ts)
                last_full = now
            else:
                best = fast_scan(pid, region, last_addr, last_ts)
            if best:
                ts, title, sid, addr = best
                if last_ts < 0:
                    last_ts = ts
                else:
                    delta = (ts - last_ts) & 0xffffffff
                    if delta == 0 or delta > MAX_FWD_US:
                        best = None
                if best:
                    last_ts = ts
                    last_addr = addr
                    last_progress = now
                    stall_nagged = False
                if best and title and META_RE.match(title):
                    # v7.4：扫到的是「作曲：xx / 作词：xx」这类元信息（换歌或开头才出现），
                    # 它不是歌词。把它当换歌信号：清掉上一首的残句，绝不把元信息打到风挡上。
                    if ts != last_meta_ts:
                        last_meta_ts = ts
                        last_title = ''
                        last_sid = sid
                        last_change = now
                        first_shown = 0.0
                        okc = push_lyric('')
                        if okc:
                            clear_ok = True; last_clear = now
                        last_ts = -1; last_addr = None
                        save_state(ts, sid, '')
                        log('meta-line clear id=%s ok=%s' % (sid, okc))
                # v7.9：元信息行除了「首次出现时清屏」之外，还必须永远不许进上屏分支。
                # 原先只靠 if ts != last_meta_ts 清一次，第二轮 ts 相同、last_title 已被置空，
                # 于是掉进这个 elif 把「作曲：伍乐城」当歌词推上风挡（实测 09:14:50 抓到的）。
                elif best and title and (not stall_nagged) and (not META_RE.match(title)) and lyric_text_ok(pid, addr, title) and (not need_title_hold(pid, title, addr)) and (title != last_title or (sid and sid != last_sid)):
                    last_title = title
                    last_sid = sid
                    last_change = now
                    first_shown = 0.0
                    log('new-line id=%s' % sid)
                    if push_lyric(title):
                        last_post = now; clear_ok = False
                        save_state(ts, sid, title)
                    elif now - last_err_log > 10:
                        log('push failed'); last_err_log = now
            if (not stall_nagged) and now - last_change > STALL_RESYNC and now - last_resync > 1.0:
                last_resync = now
                raw = full_scan(pid, region, -1)
                if raw:
                    cand = raw
                    nxt = full_scan(pid, region, raw[0])
                    if nxt:
                        cand = nxt
                    rts, rtitle, rsid, raddr = cand
                    if rtitle and (not lyric_text_ok(pid, raddr, rtitle)):
                        last_ts = rts; last_addr = raddr
                        rtitle = ''
                    if rtitle and (rtitle != last_title or (rsid and rsid != last_sid)):
                        last_ts = rts
                        last_addr = raddr
                        last_title = rtitle
                        last_sid = rsid
                        last_change = now
                        first_shown = 0.0
                        log('resync id=%s' % rsid)
                        if push_lyric(rtitle):
                            last_post = now; clear_ok = False
                            save_state(rts, rsid, rtitle)
                        elif now - last_err_log > 10:
                            log('push failed'); last_err_log = now
        # v7.7 心跳续刷：HUD daemon 实测收到歌词后约 10 秒不再收到刷新就自己清空
        # （手动推一句后 t+9s 仍有字、t+12s 变空）。原来只在「播放中且不在闸门」时刷新，
        # 播放状态一抖进闸门就停刷 → 10 秒后屏幕必灭，这是「一下有一下没有」的另一半。
        # 现在只要屏上有词就无条件续刷，与播放状态、闸门状态无关。
        if last_title and now - last_post >= PUSH_REFRESH:
            # v8.6：续刷前再核一次。任何一条路径把曲名/元信息塞进 last_title，
            # 都会在这里被拦下清掉，不会再被「每 0.8 秒续刷」顶回风挡。
            if last_addr is not None and pid and (not lyric_text_ok(pid, last_addr, last_title)):
                last_title = ''; last_sid = ''
            elif push_lyric(last_title):
                last_post = now
            elif now - last_err_log > 10:
                log('refresh failed'); last_err_log = now
        # v6.3/v6.8：不播放就清 HUD（下车、断蓝牙、暂停后都不留上一首）
        # 清屏失败（daemon 还没拉起/重启）不会等 60 秒，每 0.5 秒重试直到成功
        if not playing:
            # v8.2 根治「用手机跟我说话歌词就没了」：蓝牙音乐被电话、语音助手、对讲抢麦时，
            # mediaBTAudio 的 playStatus 会从 playing 变 paused（实车一通话就 paused）。
            # v8.1 只要不播放满 IDLE_CLEAR=8 秒就擦屏，于是说一句话歌词就消失，而且恢复后
            # 还要等下一句真实推进才重新出词（用户实测：只有切歌才又出现）。
            # 现在：paused = 保屏（当前句锁住续刷），只有源真 stopped/idle 满 STOP_CLEAR 秒
            # （下车、断蓝牙）或长暂停满 PAUSE_HOLD_CLEAR 秒才清屏。
            _st2 = audio_status()
            if _st2 in ('stopped', 'idle', 'disconnected'):
                stop_since = stop_since or now
            else:
                stop_since = 0.0
            hard_stop = bool(stop_since) and (now - stop_since >= STOP_CLEAR)
            long_pause = bool(idle_since) and (now - idle_since >= PAUSE_HOLD_CLEAR)
            if (hard_stop or long_pause) and now - last_clear_try >= 0.5:
                last_clear_try = now
                okc = push_lyric('')
                last_clear = now
                if okc:
                    clear_ok = True
                last_title = ''; last_sid = ''; last_ts = -1; last_addr = None
                stall_nagged = True; confirm_count = 0
                idle_since = 0.0; stop_since = 0.0
                idle_trust = True
                first_shown = 0.0
                last_change = now
                log('idle-clear ok=%s reason=%s' % (okc, 'stopped' if hard_stop else 'pause-long'))
        # v7.1 首句直显后的验收：FIRST_VERIFY 秒内时间戳一点没前进 = 扫到的是旧句，撤下来进闸门
        if first_shown and (not stall_nagged) and now - first_shown >= FIRST_VERIFY and last_progress <= first_mark:
            okc = push_lyric('')
            if okc:
                clear_ok = True
            last_clear = now; last_clear_try = now
            stall_nagged = True
            confirm_count = 0
            last_ts = -1; last_addr = None
            last_title = ''; last_sid = ''
            last_probe = now
            first_shown = 0.0
            log('first-stale clear ok=%s' % okc)
        # 报 playing 但歌词时间戳不动（隔夜假播放/暂停状态没复位）：清屏并退回闸门
        if playing and (not stall_nagged) and now - last_progress >= STALL_CLEAR:
            # v7.8：判「停滞」前先看是不是同一首歌的同一句。同一首（sid 一致）里歌词区停着不动，
            # 通常是这句还在唱 / 歌尾长句，擦掉会让屏幕长时间空着（实测「我一言难尽」停句 2.5 分钟
            # 被擦，空屏 80 秒）。只有 sid 变了（换歌）或根本扫不到句，才清屏退回闸门。
            cur = None
            if pid and region:
                cur = full_scan(pid, region, -1)
            if cur and last_sid and cur[2] == last_sid:
                last_progress = now; last_probe = now
                log('stall-hold id=%s (同一首停句，保持显示)' % cur[2])
            else:
                okc = push_lyric('')
                if okc:
                    clear_ok = True
                last_title = ''; last_sid = ''
                last_clear = now; last_clear_try = now
                stall_nagged = True
                confirm_count = 0
                last_probe = now
                log('stall-clear ok=%s' % okc)
        time.sleep(LOOP)

if __name__ == '__main__':
    main()
