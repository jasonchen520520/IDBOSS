#!/data/idboss/py311/bin/python3
# -*- coding: utf-8 -*-
# Bluetooth media lyric -> HUD (IDBOSS) v6.2
# 10Hz fast window scan + 2Hz full fallback, wrap-safe, auto resync when timestamp drifts.
import os, sys, time, json, socket, urllib.request

HUD = 'http://127.0.0.1:8100/lyric'
PIDFILE = '/tmp/bt_hud_lyric.pid'
LOGFILE = '/data/local/hud/bt_hud_lyric.log'
SCAN_WIN = 16 * 1024 * 1024
LOOP = 0.10
FULL_EVERY = 0.50
AUDIO_EVERY = 0.50
FAST_BELOW = 256 * 1024
FAST_ABOVE = 1024 * 1024
PUSH_REFRESH = 0.8
MAX_FWD_US = 600000000
STALL_RESYNC = 2.5

def log(msg):
    try:
        with open(LOGFILE, 'a', encoding='utf-8') as f:
            f.write(time.strftime('%Y-%m-%d %H:%M:%S ') + msg + '\n')
        if os.path.getsize(LOGFILE) > 131072:
            data = open(LOGFILE, 'rb').read()[-32768:]
            open(LOGFILE, 'wb').write(data)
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
    log('bt_hud_lyric v6.2 start (wrap-safe+keepalive+resync+no-title-log) pid=%d' % os.getpid())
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
    last_err_log = 0.0

    while True:
        now = time.time()
        if pid is None or not os.path.exists('/proc/%d' % pid) or now - last_map_check > 10:
            last_map_check = now
            newpid = find_btapp_pid()
            if newpid is None:
                if last_title:
                    push_lyric('')
                    log('btapp gone clear')
                pid = None; region = None; last_addr = None; last_title = ''; last_sid = ''
            elif newpid != pid or region is None:
                if newpid != pid and last_title:
                    push_lyric('')
                    log('btapp restarted clear')
                pid = newpid
                region = heap_region(pid)
                last_addr = None; last_ts = -1; last_title = ''; last_sid = ''
                last_change = now
                log('btapp pid=%s region=%s' % (pid, ('%x-%x' % region) if region else 'none'))

        if now - last_audio >= AUDIO_EVERY:
            last_audio = now
            p = audio_playing()
            if p != playing:
                log('mediaBTAudio playing=%s' % p)
                playing = p
                if playing:
                    last_addr = None; last_ts = -1; last_full = 0; last_change = now
                else:
                    # 暂停/断开立即清 HUD，别等 TTL，也别把上一首留在玻璃上
                    push_lyric('')
                    last_title = ''; last_sid = ''
                    last_addr = None; last_ts = -1

        if playing and pid and region:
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
                if best and title and (title != last_title or (sid and sid != last_sid)):
                    last_title = title
                    last_sid = sid
                    last_change = now
                    log('new-line id=%s' % sid)
                    if push_lyric(title):
                        last_post = now
                    elif now - last_err_log > 10:
                        log('push failed'); last_err_log = now
            if now - last_change > STALL_RESYNC and now - last_resync > 1.0:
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
                        log('resync id=%s' % rsid)
                        if push_lyric(rtitle):
                            last_post = now
                        elif now - last_err_log > 10:
                            log('push failed'); last_err_log = now
            if last_title and now - last_post >= PUSH_REFRESH:
                if push_lyric(last_title):
                    last_post = now
                elif now - last_err_log > 10:
                    log('refresh failed'); last_err_log = now
        time.sleep(LOOP)

if __name__ == '__main__':
    main()