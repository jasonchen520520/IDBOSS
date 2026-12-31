#!/data/idboss/py311/bin/python3
# -*- coding: utf-8 -*-
# Bluetooth media lyric -> HUD (IDBOSS) v7.1
# 10Hz fast window scan + 2Hz full fallback, wrap-safe, auto resync when timestamp drifts.
# v7.1：真空闲升沿秒认 + 首句直显（最短时间上屏）+ 旧句状态比对，隔夜残留不外漏。
import os, sys, time, json, socket, urllib.request

HUD = 'http://127.0.0.1:8100/lyric'
PIDFILE = '/tmp/bt_hud_lyric.pid'
LOGFILE = '/data/local/hud/bt_hud_lyric.log'
SCAN_WIN = 6 * 1024 * 1024   # 全区扫只留末尾 6MB（原来 16MB，每轮 16MB×5 次/秒把车机 IO 拖到 load 50+）
LOOP = 0.05
FULL_EVERY = 0.80      # 全区扫描降到约 1.7 次/秒（原来 5 次/秒，实测 CPU 33%，车机发烫卡顿）；区间用 fast_scan 补
AUDIO_EVERY = 0.35
FAST_BELOW = 256 * 1024
FAST_ABOVE = 1024 * 1024
PUSH_REFRESH = 0.8
MAX_FWD_US = 600000000
STALL_RESYNC = 4.0     # 一句词停 4 秒才重扫（原来 2.5 秒，重扫是双份全区扫，太费）
IDLE_CLEAR = 3.0      # 非播放连续 3 秒才清 HUD（原来 1 秒，切歌空档一闪一灭）
IDLE_RECLEAR = 60.0   # 空闲期间每 60 秒补清一次，防某次清理失败留残句
STALL_CLEAR = 45.0    # 报 playing 但歌词时间戳 12 秒不动 = 假播放，清屏
PROBE_EVERY = 0.25    # 待确认时每 0.25 秒轻探一次（原来 1 秒，切歌后空白太久）
PLAY_DEBOUNCE = 2.5   # 蓝牙报播放/暂停必须稳定这么久才认，防状态抖动导致歌词一闪一灭
CONFIRM_LINES = 2     # 连上后必须看到歌词时间戳连续前进 2 次，才算真的在放歌
CONFIRM_WINDOW = 20.0  # 两次前进必须在 5 秒内，否则重新计数（单条旧歌词永远过不了门）
TRUST_IDLE = 2.0      # v7.1 真空闲坐实这么久后，一升沿直接认播放（不再等 2.5 秒去抖）
FIRST_VERIFY = 4.0    # v7.1 首句直显后 4 秒时间戳没前进 = 旧句，撤下来进闸门
STATE_FILE = '/data/local/hud/bt_hud_lyric.state'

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

def full_scan(pid, region, base_ts=-1):
    a, b = region
    s = max(a, b - SCAN_WIN)
    return read_scan(pid, s, b, base_ts)

def fast_scan(pid, region, addr, base_ts=-1):
    a, b = region
    s = max(a, addr - FAST_BELOW)
    e = min(b, addr + FAST_ABOVE)
    return read_scan(pid, s, e, base_ts)

def audio_playing():
    try:
        with urllib.request.urlopen('http://[::1]:49253/audiomanagement/sources/07944a49-863c-52db-8c01-0995e3b50048', timeout=1.2) as r:
            d = json.loads(r.read().decode('utf-8', 'ignore'))
        return (d.get('data') or {}).get('playStatus') == 'playing'
    except Exception:
        return False

def push_lyric(text, next_text=''):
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
    log('bt_hud_lyric v7.1 start (trust-idle+first-live+stale-state) pid=%d clear=%s' % (os.getpid(), clear_ok))
    pid = None
    region = None
    last_map_check = 0.0
    last_addr = None
    last_ts = -1
    last_title = ''
    last_sid = ''
    last_post = 0.0
    last_change = 0.0
    last_full = 0.0
    last_audio = 0.0
    last_resync = 0.0
    playing = False
    idle_trust = True      # v7.1：空闲已坐实，一升沿就是真实开播
    last_err_log = 0.0
    idle_since = 0.0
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
                    playing = True; pending = None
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
                        stale = bool(base) and st_ts >= 0 and base[0] == st_ts and (not st_sid or base[2] == st_sid)
                        if base and not stale:
                            last_ts = base[0]; last_addr = base[3]
                            last_title = base[1]; last_sid = base[2]
                            stall_nagged = False
                            confirm_count = 0
                            if push_lyric(base[1]):
                                last_post = now; clear_ok = False
                                save_state(base[0], base[2], base[1])
                                # 有上次状态可比对（st_ts>=0）就信首句直显，不再 4 秒后撤，
                                # 免把慢歌的前奏句判成旧句导致一灭一亮；没有状态才留兜底验收
                                if st_ts < 0:
                                    first_shown = now
                                    first_mark = now
                            else:
                                clear_ok = False
                            log('live-first id=%s clear=%s' % (base[2], not clear_ok))
                        else:
                            stall_nagged = True
                            confirm_count = 0
                            okc = push_lyric('')
                            clear_ok = okc; last_clear = now; last_clear_try = now
                            log('base ts set, wait for real progress clear=%s%s' % (okc, ' (旧句,进闸门)' if stale else ''))
                    else:
                        idle_since = now
                        stall_nagged = True
                        confirm_count = 0
                        first_shown = 0.0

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
                    last_title = pr[1]; last_sid = pr[2]
                    if confirm_count and now - last_progress > CONFIRM_WINDOW:
                        confirm_count = 0
                    confirm_count += 1
                    last_progress = now
                    if confirm_count >= CONFIRM_LINES:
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
                if best and title and (not stall_nagged) and (title != last_title or (sid and sid != last_sid)):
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
            if last_title and now - last_post >= PUSH_REFRESH:
                if push_lyric(last_title):
                    last_post = now
                elif now - last_err_log > 10:
                    log('refresh failed'); last_err_log = now
        # v6.3/v6.8：不播放就清 HUD（下车、断蓝牙、暂停后都不留上一首）
        # 清屏失败（daemon 还没拉起/重启）不会等 60 秒，每 0.5 秒重试直到成功
        if not playing:
            due = (idle_since and now - idle_since >= IDLE_CLEAR) or (not clear_ok) or (now - last_clear >= IDLE_RECLEAR)
            if due and now - last_clear_try >= 0.5:
                last_clear_try = now
                okc = push_lyric('')
                last_clear = now
                if okc:
                    clear_ok = True
                last_title = ''; last_sid = ''; last_ts = -1; last_addr = None
                stall_nagged = True; confirm_count = 0
                idle_since = 0.0
                idle_trust = True
                first_shown = 0.0
                last_change = now
                log('idle-clear ok=%s' % okc)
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
