#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
IDBOSS ID4 转向灯联动 ID.Light（idlight-turn 1.0.3）
- 读取 carifservice 内存中的 blinkingState（与 turn360-blink 完全相同的只读方式，不写内存、不 ptrace、不暂停进程）。
- 只打转向灯、没开导航时：转向灯亮着期间持续循环播放 SmartLight 原厂导航转向灯效（左转打左、右转打右）；原厂每次队列项只播放两遍左右就结束，播完且转向灯仍亮时自动续播。
- 转向灯熄灭（停约 1.2 秒）后，取消本插件自己还没播完的队列项，灯带及时停。
- 不主动补灯、不改亮度/颜色，原厂氛围灯随外部光线自动开关逻辑保持不动。
- 导航优先：SmartLight 队列里已有别的前台请求（例如原厂导航）时不抢。
- 双闪默认不触发。
- 不重启车机/HMI/服务，不 Java attach，不改原厂文件；日志/状态只写 /data/idboss/state/。
"""
import fcntl
import http.client
import http.server
import json
import os
import signal
import struct
import sys
import threading
import time

VERSION = '1.0.3'
PLUGIN_DIR = '/data/idboss/plugins/idlight-turn'
CFG_PATH = os.path.join(PLUGIN_DIR, 'config.json')
STATE_DIR = '/data/idboss/state'
LOG_PATH = os.path.join(STATE_DIR, 'idlight-turn.log')
STATUS_PATH = os.path.join(STATE_DIR, 'idlight-turn-status.json')
LOCK_PATH = os.path.join(STATE_DIR, 'idlight-turn.lock')
LOG_MAX_BYTES = 131072

# BlinkReader 常量（3001 实车验证版本）
VTPTR_OFFSETS = (16, 520, 560, 768)
LIB_SUBSTR = 'libCarSSW_CarFunctionsAdapter_IVI.so'
VTABLE_VA = 0x1f89f0
BLINK_OFFSET = 0x4ec

SMART_HOST = 'fd53:7cb8:383:3::73'
SMART_PORT = 49520
SMART_BASE = '/smartlight'

DEFAULT_CFG = {
    'health_port': 47720,
    'blink_window': 1.2,
    'poll_ms': 30,
    'allow_hazard': False,
}


def load_cfg():
    out = dict(DEFAULT_CFG)
    try:
        with open(CFG_PATH, 'r', encoding='utf-8') as f:
            raw = json.load(f)
        if isinstance(raw, dict):
            for k, v in raw.items():
                if k not in out:
                    continue
                if isinstance(out[k], bool):
                    out[k] = bool(v)
                else:
                    out[k] = float(v)
    except Exception:
        pass
    out['blink_window'] = min(3.0, max(0.6, out['blink_window']))
    out['poll_ms'] = int(min(200, max(10, out['poll_ms'])))
    hp = int(out['health_port'])
    out['health_port'] = hp if 1024 <= hp <= 65535 else DEFAULT_CFG['health_port']
    return out


CFG = load_cfg()
_log_lock = threading.Lock()


def log_line(tag, msg):
    line = '%s [%s] %s' % (time.strftime('%Y-%m-%d %H:%M:%S'), tag, msg)
    with _log_lock:
        try:
            os.makedirs(STATE_DIR, exist_ok=True)
            if os.path.exists(LOG_PATH) and os.path.getsize(LOG_PATH) > LOG_MAX_BYTES:
                try:
                    os.replace(LOG_PATH, LOG_PATH + '.1')
                except OSError:
                    pass
            with open(LOG_PATH, 'a', encoding='utf-8') as f:
                f.write(line + '\n')
        except Exception:
            pass


def smart_req(method, path, body=None, timeout=1.5):
    """请求 SmartLight 服务；返回 (status, json_or_None, location)。失败抛异常由调用方处理。"""
    if not path.startswith('/'):
        path = '/' + path
    conn = http.client.HTTPConnection(SMART_HOST, SMART_PORT, timeout=timeout)
    payload = json.dumps(body, ensure_ascii=False).encode('utf-8') if body is not None else None
    headers = {'Accept': 'application/json', 'Connection': 'close'}
    if payload is not None:
        headers['Content-Type'] = 'application/json'
    try:
        conn.request(method, path, body=payload, headers=headers)
        r = conn.getresponse()
        raw = r.read()
        loc = r.getheader('Location')
        j = None
        if raw:
            try:
                j = json.loads(raw.decode('utf-8', 'replace'))
            except Exception:
                j = None
        return r.status, j, loc
    finally:
        conn.close()


class BlinkReader:
    """只读 carifservice 内存中的 blinkingState；自动定位并自检 vptr，异常时重定位。"""

    def __init__(self):
        self.pid = None
        self.memfd = None
        self.obj = None
        self.vp0 = None
        self.last_vcheck = 0.0

    def close(self):
        if self.memfd is not None:
            try:
                os.close(self.memfd)
            except Exception:
                pass
        self.memfd = None
        self.obj = None

    def _pread(self, addr, n):
        b = os.pread(self.memfd, n, addr)
        return b if b and len(b) == n else None

    def _locate_pid(self):
        try:
            entries = os.listdir('/proc')
        except Exception:
            return None
        for p in entries:
            if not p.isdigit():
                continue
            try:
                with open('/proc/%s/cmdline' % p, 'rb') as f:
                    argv0 = f.read().split(b'\x00')[0].decode('latin1')
                if argv0.endswith('/carifservice') or argv0 == 'carifservice':
                    return int(p)
            except Exception:
                continue
        return None

    def _open_pid(self, pid):
        with open('/proc/%s/maps' % pid, encoding='utf-8') as f:
            maps_lines = f.read().splitlines()
        load_base = None
        rw_regions = []
        for line in maps_lines:
            parts = line.split()
            a, b = (int(x, 16) for x in parts[0].split('-'))
            perms = parts[1]
            off = int(parts[2], 16)
            path = parts[5] if len(parts) > 5 else ''
            if LIB_SUBSTR in path and off == 0 and load_base is None:
                load_base = a
            if 'rw' in perms and 0 < (b - a) <= 64 * 1024 * 1024:
                rw_regions.append((a, b))
        if load_base is None:
            return False
        vps = [load_base + VTABLE_VA + o for o in VTPTR_OFFSETS]
        needle = struct.pack('<Q', vps[0])
        memfd = os.open('/proc/%s/mem' % pid, os.O_RDONLY)
        self.memfd = memfd
        found = None
        for a, b in rw_regions:
            pos = a
            while pos < b:
                n = min(4 * 1024 * 1024, b - pos)
                try:
                    buf = os.pread(memfd, n, pos)
                except OSError:
                    pos += n
                    continue
                idx = buf.find(needle)
                while idx >= 0:
                    fa = pos + idx
                    try:
                        tail = os.pread(memfd, 24, fa + 8)
                    except OSError:
                        tail = None
                    if tail and len(tail) == 24 and struct.unpack('<QQQ', tail) == tuple(vps[1:]):
                        found = fa
                        break
                    idx = buf.find(needle, idx + 8)
                if found is not None:
                    break
                pos += n - 8 if n > 8 else n
            if found is not None:
                break
        if found is None:
            self.close()
            return False
        self.pid = pid
        self.obj = found
        self.vp0 = vps[0]
        self.last_vcheck = time.time()
        return True

    def ensure(self):
        if self.memfd is None or self.pid is None:
            self.close()
            pid = self._locate_pid()
            if pid is None:
                return False
            try:
                return self._open_pid(pid)
            except Exception:
                self.close()
                return False
        return True

    def read_blink(self):
        if self.memfd is None or self.obj is None:
            return None
        now = time.time()
        if now - self.last_vcheck > 2.0:
            self.last_vcheck = now
            try:
                vp_b = self._pread(self.obj, 8)
            except OSError:
                vp_b = None
            if vp_b is None or struct.unpack('<Q', vp_b)[0] != self.vp0:
                self.close()
                return None
        try:
            b = self._pread(self.obj + BLINK_OFFSET, 4)
        except OSError:
            b = None
        if b is None:
            self.close()
            return None
        return struct.unpack('<I', b)[0]


class App:
    def __init__(self):
        self.lock = threading.Lock()
        self.stop_ev = threading.Event()
        self.blink_ok = False
        self.last_raw = None
        self.last_nonzero_mono = -1000.0
        self.last_nonzero_val = 0
        self.session_dir = None
        self.last_dir = None
        self.last_trigger_ts = 0.0
        self.last_http = None
        self.last_event = ''
        self.last_event_ts = 0.0
        self.purposes = {}
        self.standby_purpose = None
        self.purposes_ts = 0.0
        self.baseline_restore_count = 0
        self.own_names = set()
        self.own_queue_uris = set()
        self.last_own_name = None
        self.own_current_uri = None
        self.own_current_dir = None
        self.own_current_name = None
        self.trigger_count = 0
        self.sustain_count = 0
        self.cancel_count = 0
        self.skip_count = 0
        self.last_busy_log_ts = 0.0
        self.last_sustain_check = 0.0

    # ---------- SmartLight helpers ----------
    def get_purposes(self, force=False):
        now = time.time()
        if not force and self.purposes and self.standby_purpose and now - self.purposes_ts < 300:
            return self.purposes
        st, j, _ = smart_req('GET', SMART_BASE + '/purposes/?%24limit=100', timeout=1.5)
        if st != 200 or not isinstance(j, dict):
            raise RuntimeError('purposes HTTP %s' % st)
        found = {}
        standby = None
        for row in j.get('data') or []:
            if not isinstance(row, dict):
                continue
            uri = row.get('uri')
            name = row.get('name')
            if row.get('functionCategory') == 'standby' and isinstance(uri, str) and uri and name is not None:
                standby = {'uri': uri, 'name': str(name)}
                continue
            if row.get('functionCategory') != 'navigation' or row.get('functionName') != 'direction':
                continue
            val = row.get('functionValue')
            if isinstance(val, list):
                val = val[0] if val else ''
            if val not in ('left', 'right'):
                continue
            if isinstance(uri, str) and uri and name is not None:
                found[val] = {'uri': uri, 'name': str(name), 'priority': row.get('priority')}
        if 'left' not in found or 'right' not in found:
            raise RuntimeError('smartlight navigation direction purposes missing: %s' % sorted(found))
        self.purposes = found
        if standby is not None:
            self.standby_purpose = standby
        self.purposes_ts = now
        return found

    def _row_purpose_uri(self, row):
        p = row.get('purpose')
        if isinstance(p, dict):
            return p.get('uri')
        if isinstance(p, str):
            return p
        return None

    def _is_standby_row(self, row):
        sb = self.standby_purpose
        if not sb:
            return False
        pu = self._row_purpose_uri(row)
        if isinstance(pu, str) and pu == sb['uri']:
            return True
        return (not pu) and str(row.get('name')) == sb['name']

    def queue_rows(self):
        st, j, _ = smart_req('GET', SMART_BASE + '/queuedpurposes/', timeout=1.2)
        if st != 200 or not isinstance(j, dict):
            raise RuntimeError('queuedpurposes HTTP %s' % st)
        return [r for r in (j.get('data') or []) if isinstance(r, dict)]

    def trigger(self, direction, reason):
        now = time.time()
        try:
            purposes = self.get_purposes()
            target = purposes[direction]
            rows = self.queue_rows()
            # 导航/其它来源优先：只认我们自己 POST 返回的队列 URI；
            # 同名的原厂导航请求（name 同样是 14/15）也绝不会被当成自己的。
            foreign = []
            for r in rows:
                if self._is_standby_row(r):
                    # 原厂 standby 待机灯效是底灯；新 POST 会自动替换它
                    continue
                nm = str(r.get('name'))
                uri = r.get('uri')
                if not isinstance(uri, str):
                    uri = ''
                if nm in self.own_names and uri in self.own_queue_uris:
                    if nm == target['name']:
                        # 本方向上一次效果还没播完，不重复叠
                        self.last_own_name = nm
                        self._event('skip_same_pending', 'dir=%s name=%s uri=%s' % (direction, nm, uri))
                        return False
                    continue  # 我们自己上一个方向的效果，允许新方向覆盖
                foreign.append('%s:%s' % (nm, uri))
            if foreign:
                self.skip_count += 1
                # 持续续播时每 0.25 秒会重试一次，别把日志刷爆
                if reason != 'blink_sustain' or now - self.last_busy_log_ts >= 2.0:
                    self.last_busy_log_ts = now
                    self._event('skip_busy', 'dir=%s foreign=%s' % (direction, ','.join(foreign)))
                return False
            body = {'name': target['name'], 'purpose': target['uri']}
            st, j, loc = smart_req('POST', SMART_BASE + '/queuedpurposes/', body=body, timeout=1.5)
            self.last_http = {'ts': now, 'dir': direction, 'status': st, 'location': loc}
            if 200 <= st < 300:
                self.last_own_name = target['name']
                self.own_names.add(target['name'])
                p = None
                if isinstance(loc, str) and loc:
                    if loc.startswith('http'):
                        # 从绝对 Location 中取路径
                        idx = loc.find('/smartlight/')
                        p = loc[idx:] if idx >= 0 else loc
                    else:
                        p = loc
                    if not p.startswith('/smartlight/'):
                        p = '/smartlight' + (p if p.startswith('/') else '/' + p)
                    self.own_queue_uris.add(p)
                self.own_current_uri = p
                self.own_current_dir = direction
                self.own_current_name = target['name']
                self.trigger_count += 1
                if reason == 'blink_sustain':
                    self.sustain_count += 1
                self.last_trigger_ts = now
                self._event('trigger', 'dir=%s name=%s http=%s loc=%s reason=%s' % (
                    direction, target['name'], st, loc, reason))
                return True
            self._event('trigger_fail', 'dir=%s status=%s' % (direction, st))
            return False
        except Exception as exc:
            self._event('trigger_error', 'dir=%s err=%s' % (direction, exc))
            return False

    def own_pending(self, direction):
        """当前转向方向是否还有本插件自己发出的灯效在队列里。
        返回 True=本插件效果仍在播或查询异常(本轮不重复发)；False=已播完/不在队列，需要续播。"""
        try:
            target = self.get_purposes().get(direction)
            if not target:
                return False
            rows = self.queue_rows()
        except Exception as exc:
            self._event('queue_err', 'dir=%s err=%s' % (direction, exc))
            return True
        uri = self.own_current_uri
        if uri:
            for r in rows:
                if r.get('uri') == uri and str(r.get('name')) == target['name']:
                    return True
            # 自己的队列项已经播完消失，清理记录，等调用方续播
            self.own_queue_uris.discard(uri)
            self.own_current_uri = None
            self.own_current_dir = None
            self.own_current_name = None
        return False

    def stand_down(self):
        """转向灯结束：取消自己的队列项，灯带及时停；不主动补灯，保持原厂光线感应自动控制。"""
        uri = self.own_current_uri
        self.own_current_uri = None
        self.own_current_dir = None
        self.own_current_name = None
        if not uri:
            return
        try:
            rows = self.queue_rows()
            still = any(r.get('uri') == uri for r in rows)
            if still:
                st, j, _ = smart_req('DELETE', uri, timeout=1.2)
                self.cancel_count += 1
                self._event('cancel', 'uri=%s http=%s' % (uri, st))
        except Exception as exc:
            self._event('cancel_error', 'uri=%s err=%s' % (uri, exc))
        finally:
            self.own_queue_uris.discard(uri)

    def _event(self, tag, msg):
        self.last_event = '%s %s' % (tag, msg)
        self.last_event_ts = time.time()
        log_line(tag, msg)

    # ---------- main loop ----------
    def run(self):
        reader = BlinkReader()
        last_ensure_fail = 0.0
        last_status_write = 0.0
        last_purpose_fail_log = 0.0
        try:
            while not self.stop_ev.is_set():
                loop0 = time.monotonic()
                val = reader.read_blink() if reader.memfd is not None else None
                if val is None:
                    if loop0 - last_ensure_fail >= 3.0 or reader.pid is not None:
                        ok = reader.ensure()
                        if not ok:
                            last_ensure_fail = loop0
                    val = reader.read_blink() if reader.memfd is not None else None
                now_mono = time.monotonic()
                now_wall = time.time()
                direction = None
                reason = ''
                ended = False
                sustain_dir = None
                with self.lock:
                    if val is None:
                        self.blink_ok = False
                        self.last_raw = None
                    else:
                        self.blink_ok = True
                        self.last_raw = val
                        if val in (1, 2, 3):
                            self.last_nonzero_mono = now_mono
                            self.last_nonzero_val = val
                    recent = self.blink_ok and (now_mono - self.last_nonzero_mono <= CFG['blink_window'])
                    if not recent:
                        # 读内存失败(blink_ok=False)不算转向灯结束，等恢复后再判断，避免误取消灯效
                        if self.blink_ok:
                            if self.session_dir is not None:
                                ended = True
                            self.session_dir = None
                    else:
                        lv = self.last_nonzero_val
                        if lv == 1:
                            cur_dir = 'left'
                        elif lv == 2:
                            cur_dir = 'right'
                        elif lv == 3 and CFG['allow_hazard']:
                            cur_dir = 'hazard'
                        else:
                            cur_dir = None
                        if cur_dir is None:
                            if self.session_dir is not None:
                                ended = True
                            self.session_dir = None
                        elif cur_dir != self.session_dir:
                            self.session_dir = cur_dir
                            self.last_dir = cur_dir
                            if cur_dir in ('left', 'right'):
                                # trigger outside lock (network)
                                direction = cur_dir
                                reason = 'blink_edge val=%s' % lv
                        else:
                            sustain_dir = cur_dir
                if direction:
                    self.trigger(direction, reason)
                    self.last_sustain_check = time.monotonic()
                    if self.session_dir in ('left', 'right'):
                        sustain_dir = self.session_dir
                elif ended:
                    self.last_sustain_check = 0.0
                    self.stand_down()
                # 转向灯还亮着：原厂队列项播完（约两遍流水）就自动续播，直到转向灯熄灭
                if sustain_dir in ('left', 'right') and not ended:
                    if now_mono - self.last_sustain_check >= 0.25:
                        self.last_sustain_check = now_mono
                        if not self.own_pending(sustain_dir):
                            if self.session_dir == sustain_dir:
                                self.trigger(sustain_dir, 'blink_sustain')
                # 周期写状态文件（供排查）
                if now_wall - last_status_write >= 2.0:
                    last_status_write = now_wall
                    self.write_status()
                # 预热 purposes（失败安静重试）
                if not self.purposes and now_wall - last_purpose_fail_log >= 10.0:
                    try:
                        self.get_purposes(force=True)
                        log_line('purposes', 'loaded: %s' % json.dumps(self.purposes, ensure_ascii=False))
                    except Exception as exc:
                        last_purpose_fail_log = now_wall
                        log_line('purposes_err', str(exc))
                dt = time.monotonic() - loop0
                self.stop_ev.wait(max(0.005, CFG['poll_ms'] / 1000.0 - dt))
        finally:
            reader.close()

    def snapshot(self):
        with self.lock:
            return {
                'version': VERSION,
                'pid': os.getpid(),
                'ok': bool(self.blink_ok and self.purposes and len(self.purposes) == 2),
                'blink_ok': self.blink_ok,
                'last_raw': self.last_raw,
                'last_dir': self.last_dir,
                'session_dir': self.session_dir,
                'last_trigger_ts': self.last_trigger_ts,
                'last_http': self.last_http,
                'last_event_ts': self.last_event_ts,
                'last_event': self.last_event,
                'last_event_ts': self.last_event_ts,
                'purposes': self.purposes,
                'trigger_count': self.trigger_count,
                'sustain_count': self.sustain_count,
                'cancel_count': self.cancel_count,
                'baseline_restore_count': self.baseline_restore_count,
                'own_current_uri': self.own_current_uri,
                'own_current_dir': self.own_current_dir,
                'skip_count': self.skip_count,
                'smartlight': 'http://[%s]:%d%s/' % (SMART_HOST, SMART_PORT, SMART_BASE),
            }

    def write_status(self):
        try:
            os.makedirs(STATE_DIR, exist_ok=True)
            tmp = STATUS_PATH + '.tmp'
            with open(tmp, 'w', encoding='utf-8') as f:
                json.dump(self.snapshot(), f, ensure_ascii=False, indent=2)
                f.write('\n')
            os.replace(tmp, STATUS_PATH)
        except Exception:
            pass


def make_handler(app):
    class H(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path.split('?')[0] not in ('/health', '/state', '/'):
                self.send_response(404)
                self.end_headers()
                return
            body = json.dumps(app.snapshot(), ensure_ascii=False).encode('utf-8')
            self.send_response(200)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            try:
                self.wfile.write(body)
            except Exception:
                pass

        def log_message(self, fmt, *args):
            pass
    return H


def main():
    os.makedirs(STATE_DIR, exist_ok=True)
    lock_fd = os.open(LOCK_PATH, os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.stderr.write('idlight-turn already running\n')
        return 1
    with open(LOCK_PATH + '.pid', 'w') as f:
        f.write(str(os.getpid()))

    app = App()
    httpd = http.server.ThreadingHTTPServer(('127.0.0.1', CFG['health_port']), make_handler(app))
    httpd.daemon_threads = True
    threading.Thread(target=httpd.serve_forever, daemon=True, name='health-http').start()

    def on_signal(signum, frame):
        app.stop_ev.set()

    signal.signal(signal.SIGTERM, on_signal)
    signal.signal(signal.SIGINT, on_signal)
    log_line('start', 'idlight-turn %s pid=%d cfg=%s' % (VERSION, os.getpid(), json.dumps(CFG)))
    try:
        app.run()
    finally:
        httpd.shutdown()
        app.write_status()
        log_line('stop', 'idlight-turn exiting pid=%d' % os.getpid())
    return 0


if __name__ == '__main__':
    sys.exit(main())

