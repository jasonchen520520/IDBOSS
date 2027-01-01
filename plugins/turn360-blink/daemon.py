#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
IDBOSS ID4 打转向自动360（turn360-blink 1.1.0）
- 纯 Python 标准库，只用 /data/idboss/py311/bin/python3 -B -u 运行。
- 转向信号：只读 /proc/<carifservice>/mem（os.O_RDONLY + os.pread，不写内存、不 ptrace attach、不暂停进程）。
- 开/关 360：只走原厂泊车 REST（::1:49666 的 viewSwitches + systemStates，DisplaySpeed 29721 取车速）。
- 红线：绝不重启车机/服务，绝不 systemctl，绝不杀或重启 HMI/carifservice/viwics，绝不 Java attach、改布局或拉起原厂 UI；
  所有日志/锁/状态文件只写 /data/idboss/state/，零 /tmp 与共享内存落盘。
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
from urllib.parse import urlsplit

VERSION = '1.1.5'
PLUGIN_DIR = '/data/idboss/plugins/turn360-blink'
CFG_PATH = os.path.join(PLUGIN_DIR, 'config.json')
STATE_DIR = '/data/idboss/state'
LOG_PATH = os.path.join(STATE_DIR, 'turn360-blink.log')
STATUS_PATH = os.path.join(STATE_DIR, 'turn360-blink-status.json')
LOCK_PATH = os.path.join(STATE_DIR, 'turn360-blink.lock')
LOG_MAX_BYTES = 131072

# BlinkReader 定位常量（与 3001 实车验证版本完全一致）
VTPTR_OFFSETS = (16, 520, 560, 768)
LIB_SUBSTR = 'libCarSSW_CarFunctionsAdapter_IVI.so'
VTABLE_VA = 0x1f89f0
BLINK_OFFSET = 0x4ec
PARK_HOST = '::1'
PARK_PORT = 49666
SPEED_HOST = 'fd53:7cb8:383:3::73'
SPEED_PORT = 29721
DM_HOST = '::1'
DM_PORT = 49600

ALLOWED_VPS = ('nothing', 'rearView', 'frontView', 'sideViewLeft', 'sideViewRight', 'sideViewBoth', 'darkView')
ALLOWED_VPS_MODE = (
    'noMode', 'parkBox', 'parallelToRoad', 'crossing', 'trailerHitch',
    'sideViewFocusFront', 'sideViewFocusRear', 'sideViewFocusFrontRear',
    'parkingSpotVisualisation', 'bumperProtection', 'lastMode',
)
PROJECTION_SURFACES = ('appconnect', 'carlife', 'baiducarlife')

DEFAULT_CFG = {
    'open_speed': 14.0,          # 允许自动弹的最高车速（km/h），硬上限 15.0（原厂 16~17 必断流）
    'rearm_speed': 10.0,         # 被速度锁打掉后，车速降到该值以下才重新允许自动弹
    'close_delay': 10.0,         # 转向灯停止闪烁后保持秒数再自动关（轻拨闪 3 下自动停，给 10s 不至于立刻关）
    'blink_window': 1.2,         # 0.4s 亮灭相位下，距最近一次非零值多久内算“还在打灯”
    'allow_hazard': False,       # 双闪是否也触发（默认不触发，避免应急停车双闪抢屏）
    'external_close_backoff': 15.0,  # 用户手动关掉后的基础冷却秒数（且需本轮灯灭 >=1.5s 才再武装）
    'health_port': 47710,        # 127.0.0.1 只读健康接口端口
    'left_view': 'frontView',        # 左转向请求的 vps：大屏显示原厂“前部”视野（左鸟瞰+右前摄像头），实车抓屏确认完整出图
    'right_view': 'frontView',       # 右转向请求的 vps：同上，左右转向统一显示前部视野
    'left_vps_mode': 'bumperProtection',  # 原厂前保险杠视角：视野宽且无黄绿红距离线，实车确认
    'right_vps_mode': 'bumperProtection', # 同上
    'view_bird': '2D_BirdView',     # 必须带鸟瞰视角（2D/3D）；实车实测 vpsBirdView=nothing 时 ECU 视频流掉到约 144~698 包/秒导致黑屏，带 2D_BirdView 约 2500 包/秒正常出图
    'open_first_then_view': True,   # True=先激活 activeNormal 再发视角切换（符合原厂规范“不可用视角不得请求”）
    'view_settle_sec': 0.25,        # 激活 360 后等视角服务就绪再切视角的秒数
    'carlife_probe': True,          # 只读轮询 displaymanagement 记录开 360 前后 CarLife 是否在前台（不做 attach）
}


def clamp_cfg(raw):
    """把 config.json 的数值安全收敛到合理区间，非法值回落默认。"""
    out = dict(DEFAULT_CFG)
    if isinstance(raw, dict):
        for k, v in raw.items():
            if k in out:
                if k in ('left_view', 'right_view'):
                    if isinstance(v, str) and v in ALLOWED_VPS:
                        out[k] = v
                    continue
                if k in ('left_vps_mode', 'right_vps_mode'):
                    if isinstance(v, str) and v in ALLOWED_VPS_MODE:
                        out[k] = v
                    continue
                if k == 'view_bird':
                    if isinstance(v, str) and v in ('2D_BirdView', '3D_BirdView'):
                        out[k] = v
                    continue
                try:
                    if isinstance(out[k], bool):
                        out[k] = bool(v)
                    else:
                        out[k] = float(v)
                except Exception:
                    pass
    out['open_speed'] = min(15.0, max(2.0, out['open_speed']))
    out['rearm_speed'] = max(0.0, min(out['rearm_speed'], out['open_speed'] - 1.0))
    out['close_delay'] = min(60.0, max(3.0, out['close_delay']))
    out['blink_window'] = min(3.0, max(0.6, out['blink_window']))
    out['external_close_backoff'] = min(120.0, max(5.0, out['external_close_backoff']))
    out['view_settle_sec'] = min(2.0, max(0.0, out['view_settle_sec']))
    hp = int(out['health_port'])
    out['health_port'] = hp if 1024 <= hp <= 65535 else DEFAULT_CFG['health_port']
    return out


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


def http_json(host, port, method, path, body=None, timeout=1.5):
    if not path.startswith('/'):
        path = '/' + path
    conn = http.client.HTTPConnection(host, port, timeout=timeout)
    payload = json.dumps(body).encode('utf-8') if body is not None else None
    headers = {'Accept': 'application/json', 'Connection': 'close'}
    if payload is not None:
        headers['Content-Type'] = 'application/json'
    try:
        conn.request(method, path, body=payload, headers=headers)
        r = conn.getresponse()
        raw = r.read()
        loc = r.getheader('Location')
        if r.status >= 400:
            return r.status, None, loc
        j = json.loads(raw.decode('utf-8', 'replace')) if raw else {}
        return r.status, j, loc
    finally:
        conn.close()


def _rel_parking_path(uri):
    """把返回的 uri 归一化为相对路径，强制只请求本机 ::1:49666 /parking/ 下路径。"""
    if not uri or not isinstance(uri, str):
        return None
    p = urlsplit(uri).path
    if not p.startswith('/parking/'):
        return None
    return p


class BlinkReader:
    """只读 carifservice 内存中的 blinkingState。自动定位并自检 vptr，异常时重定位。"""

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


def fetch_speed_kmh(timeout=0.8):
    """同步读一次 DisplaySpeed 实时车速；读不到返回 None（未知时不允许自动开）。"""
    st, j, _ = http_json(SPEED_HOST, SPEED_PORT, 'GET', '/DisplaySpeed/speeds/', timeout=timeout)
    if st != 200 or not isinstance(j, dict):
        return None
    data = j.get('data') or []
    for want in ('velocityPrimaryHiRes', 'velocityPrimary'):
        for it in data:
            if not isinstance(it, dict):
                continue
            if it.get('type') == want or it.get('name') == want:
                v = it.get('currentValue')
                if v is None:
                    continue
                try:
                    fv = float(v)
                except Exception:
                    continue
                if 0.0 <= fv < 300.0:
                    return fv
    return None


class BlinkSampler(threading.Thread):
    """后台 30ms 采样转向相位，记录最近一次非零闪烁时间与方向，主循环做 HTTP 也不会漏采样。"""

    def __init__(self, stop_ev):
        super().__init__(daemon=True, name='blink-sampler')
        self.stop_ev = stop_ev
        self.lock = threading.Lock()
        self.last_nonzero_mono = -1000.0
        self.last_nonzero_val = 0
        self.last_raw_val = None
        self.ok = False
        self.samples = 0

    def snapshot(self):
        with self.lock:
            return {
                'last_nonzero_mono': self.last_nonzero_mono,
                'last_nonzero_val': self.last_nonzero_val,
                'last_raw_val': self.last_raw_val,
                'ok': self.ok,
            }

    def run(self):
        reader = BlinkReader()
        last_ensure_fail = 0.0
        try:
            while not self.stop_ev.is_set():
                t0 = time.monotonic()
                val = reader.read_blink() if reader.memfd is not None else None
                if val is None:
                    if t0 - last_ensure_fail >= 3.0 or reader.pid is not None:
                        ok = reader.ensure()
                        if not ok:
                            last_ensure_fail = t0
                    val = reader.read_blink() if reader.memfd is not None else None
                with self.lock:
                    self.samples += 1
                    if val is None:
                        self.ok = False
                        self.last_raw_val = None
                    else:
                        self.ok = True
                        self.last_raw_val = val
                        if val in (1, 2, 3):
                            self.last_nonzero_mono = time.monotonic()
                            self.last_nonzero_val = val
                dt = time.monotonic() - t0
                self.stop_ev.wait(max(0.005, 0.03 - dt))
        finally:
            reader.close()


class SpeedMonitor(threading.Thread):
    def __init__(self, stop_ev):
        super().__init__(daemon=True, name='speed-monitor')
        self.stop_ev = stop_ev
        self.lock = threading.Lock()
        self.kmh = None
        self.ts = -1000.0

    def run(self):
        while not self.stop_ev.is_set():
            try:
                v = fetch_speed_kmh(timeout=0.8)
            except Exception:
                v = None
            if v is not None:
                with self.lock:
                    self.kmh = v
                    self.ts = time.monotonic()
            self.stop_ev.wait(0.3)

    def fresh(self, max_age=1.5):
        with self.lock:
            if self.kmh is not None and (time.monotonic() - self.ts) <= max_age:
                return self.kmh
            return None


class ParkingClient:
    """原厂泊车 REST 客户端：复用已有 clients（绝不新建客户端、绝不 DELETE）。"""

    def __init__(self):
        self.sys_uri = None
        self.client_ref = None
        self.client_ref_ts = 0.0
        self.lock = threading.Lock()

    def _req(self, method, path, body=None, timeout=1.5):
        p = _rel_parking_path(path)
        if p is None:
            return 0, None, None
        try:
            return http_json(PARK_HOST, PARK_PORT, method, p, body=body, timeout=timeout)
        except Exception as e:
            return -1, {'error': str(e)[:120]}, None

    def get_view_availabilities(self):
        """只读 GET /parking/viewAvailabilities/ -> (vps_list, bird_list)；失败返回 (None, None)。"""
        st, j, _ = self._req('GET', '/parking/viewAvailabilities/', timeout=1.0)
        arr = (j or {}).get('data') if isinstance(j, dict) else None
        if st == 200 and isinstance(arr, list) and arr and isinstance(arr[0], dict):
            it = arr[0]
            vps = it.get('vps') if isinstance(it.get('vps'), list) else None
            bird = it.get('vpsBirdView') if isinstance(it.get('vpsBirdView'), list) else None
            return vps, bird
        return None, None

    def get_ecu_views(self):
        """只读 GET /parking/views/，返回精简视角列表（最多 5 条）供状态诊断；失败返回 None。"""
        st, j, _ = self._req('GET', '/parking/views/', timeout=1.0)
        arr = (j or {}).get('data') if isinstance(j, dict) else None
        if st == 200 and isinstance(arr, list):
            out = []
            for it in arr[:5]:
                if isinstance(it, dict):
                    out.append({'vps': it.get('vps'), 'vpsBirdView': it.get('vpsBirdView'), 'vpsMode': it.get('vpsMode')})
            return out
        return None

    def open_with_view(self, vps, mode='noMode', settle=0.25, after_active=True, bird='2D_BirdView'):
        """开 360 并请求指定视角。返回 (ok, detail_dict)。
        after_active=True：先 activeNormal 并回读激活，再发 viewSwitches；
        注：原厂 views 里 vps 可能是合成映射值，viewSwitches 的 HTTP 结果+激活状态为准，ecu_views 仅作诊断记录。
        """
        detail = {}
        if after_active:
            s_ok, s_http = self.set_parking_state('activeNormal')
            detail['sys_http'] = s_http
            if not s_ok:
                return False, detail
            ok, ps_after = self.wait_state(True, timeout=2.5)
            detail['state'] = ps_after
            if not ok:
                return False, detail
            if settle > 0:
                time.sleep(settle)
            vs_ok, vs_http = self.request_view(vps, mode=mode, bird=bird)
            detail['vs_http'] = vs_http
            return bool(vs_ok), detail
        vs_ok, vs_http = self.request_view(vps, mode=mode, bird=bird)
        detail['vs_http'] = vs_http
        if not vs_ok:
            return False, detail
        s_ok, s_http = self.set_parking_state('activeNormal')
        detail['sys_http'] = s_http
        if not s_ok:
            return False, detail
        ok, ps_after = self.wait_state(True, timeout=2.5)
        detail['state'] = ps_after
        return bool(ok), detail

    def get_sys_state(self):
        """返回 (parkingState, restriction_name, item_uri)；失败返回 (None, None, cached_uri)。"""
        st, j, _ = self._req('GET', '/parking/systemStates/', timeout=1.0)
        arr = (j or {}).get('data') if isinstance(j, dict) else None
        if st == 200 and arr:
            item = None
            for it in arr:
                if isinstance(it, dict) and 'parkingState' in it:
                    item = it
                    break
            if item is None and isinstance(arr[0], dict):
                item = arr[0]
            if item:
                uri = item.get('uri')
                if uri:
                    self.sys_uri = uri
                restr = (item.get('parkingRestriction') or {}).get('name')
                return item.get('parkingState'), restr, (uri or self.sys_uri)
        return None, None, self.sys_uri

    def get_client_ref(self, force=False):
        with self.lock:
            now = time.time()
            if not force and self.client_ref is not None and (now - self.client_ref_ts) < 60.0:
                return self.client_ref
        st, j, _ = self._req('GET', '/parking/clients/', timeout=1.0)
        arr = (j or {}).get('data') if isinstance(j, dict) else None
        chosen = None
        if st == 200 and arr:
            for it in arr:
                if isinstance(it, dict) and it.get('lifeMonitoringAcknowledge'):
                    if it.get('typeOfClient') == 'headUnitHMI':
                        chosen = it
                        break
                    if chosen is None:
                        chosen = it
            if chosen is None:
                for it in arr:
                    if isinstance(it, dict) and it.get('typeOfClient') == 'headUnitHMI':
                        chosen = it
                        break
            if chosen is None and isinstance(arr[0], dict):
                chosen = arr[0]
        ref = None
        if chosen:
            ref = {}
            for k in ('id', 'uri', 'name'):
                if chosen.get(k) is not None:
                    ref[k] = chosen[k]
        with self.lock:
            self.client_ref = ref
            self.client_ref_ts = now
        return ref

    def request_view(self, vps, mode='noMode', bird='2D_BirdView'):
        """POST viewSwitches；最多尝试 2 次（客户端引用失效时刷新重试一次）。返回 (ok, http_code)。"""
        base_body = {
            'ara': 'nothing', 'assistance': 'nothing', 'cta': 'nothing', 'ops': 'nothing',
            'plaIpa': 'nothing', 'tpa': 'nothing', 'vps': vps,
            'vpsMode': mode or 'noMode', 'vpsBirdView': bird if bird in ('2D_BirdView', '3D_BirdView') else '2D_BirdView',
        }
        ref = self.get_client_ref()
        for attempt in range(2):
            body = dict(base_body)
            if ref:
                body['parkingClient'] = ref
            st, _, _ = self._req('POST', '/parking/viewSwitches/', body=body, timeout=2.0)
            if st in (200, 201):
                return True, st
            ref = self.get_client_ref(force=True)
        return False, st

    def set_parking_state(self, value):
        uri = self.sys_uri or '/parking/systemStates/'
        st, _, _ = self._req('POST', uri, body={'parkingState': value}, timeout=2.0)
        return st == 200, st

    def read_item_state(self):
        uri = self.sys_uri
        if uri:
            st, j, _ = self._req('GET', uri, timeout=1.0)
            d = (j or {}).get('data') if isinstance(j, dict) else None
            if st == 200 and isinstance(d, dict) and d.get('parkingState'):
                return d.get('parkingState')
        ps, _, _ = self.get_sys_state()
        return ps

    def wait_state(self, want_active, timeout=2.5):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            last = self.read_item_state()
            if want_active and last and last != 'notActive':
                return True, last
            if not want_active and last == 'notActive':
                return True, last
            time.sleep(0.15)
        return False, last


class Decider:
    """纯状态机（不碰网络/时钟 API，便于离线全量自测）。tick 返回 (events, actions)。"""

    def __init__(self, cfg, now0=0.0):
        self.cfg = cfg
        self.started_mono = now0
        self.opened_by_us = False
        self.speed_locked_out = False
        self.block_until_blink_off = False
        self.block_dir = None
        self.cooldown_until = now0
        self.fail_streak = 0
        self.last_open_attempt = now0 - 100.0
        self.last_close_attempt = now0 - 100.0
        self.close_retries = 0
        self.open_count = 0
        self.close_count = 0
        self.ext_close_count = 0

    def status_dict(self):
        return {
            'opened_by_us': self.opened_by_us,
            'speed_locked_out': self.speed_locked_out,
            'block_until_blink_off': self.block_until_blink_off,
            'fail_streak': self.fail_streak,
            'close_retries': self.close_retries,
            'open_count': self.open_count,
            'close_count': self.close_count,
            'ext_close_count': self.ext_close_count,
        }

    def tick(self, now, blink_info, speed, pstate, restr):
        events = []
        actions = []
        if pstate is None:
            return events, actions

        lnz = blink_info.get('last_nonzero_mono', -1000.0)
        b_ok = bool(blink_info.get('ok'))
        blink_recent = b_ok and (now - lnz <= self.cfg['blink_window'])
        off_for = now - lnz
        last_val = blink_info.get('last_nonzero_val') or 0
        is_hazard = (last_val == 3)

        # 1) 速度锁存解除：车速回落 <= rearm_speed
        if self.speed_locked_out and speed is not None and speed <= self.cfg['rearm_speed'] and now >= self.cooldown_until:
            self.speed_locked_out = False
            events.append('speed_rearm: speed=%.2f <= rearm=%.1f' % (speed, self.cfg['rearm_speed']))

        # 2) 手动关闭后的封锁解除：本轮灯灭 >=1.5s 且基础退避结束；或立即改打反方向转向（左关完马上打右）
        if self.block_until_blink_off and off_for >= 1.5 and now >= self.cooldown_until:
            self.block_until_blink_off = False
            self.block_dir = None
            events.append('blink_cycle_rearm: blink_off_for=%.2f' % off_for)
        if (self.block_until_blink_off and blink_recent and last_val in (1, 2)
                and self.block_dir in (1, 2) and last_val != self.block_dir):
            events.append('opposite_turn_rearm: %d->%d' % (self.block_dir, last_val))
            self.block_until_blink_off = False
            self.block_dir = None
            self.cooldown_until = min(self.cooldown_until, now)
            self.last_open_attempt = now - 100.0  # 反方向是新意图，不受上一方向3秒节流影响

        # 3) 外部关闭检测：只处理本插件打开的，区分速度掉锁与人为关闭
        if self.opened_by_us and pstate == 'notActive':
            self.opened_by_us = False
            self.ext_close_count += 1
            is_speed_drop = (speed is not None and speed > self.cfg['open_speed']) or (
                restr == 'SPEED' and speed is not None and speed > 12.0
            )
            if is_speed_drop:
                self.speed_locked_out = True
                self.cooldown_until = max(self.cooldown_until, now + 2.0)
                events.append('ext_close_speed_latch: speed=%s restr=%s -> latch until speed<=%.1f' % (
                    speed, restr, self.cfg['rearm_speed']))
            else:
                self.block_until_blink_off = True
                self.block_dir = last_val if last_val in (1, 2) else None
                self.cooldown_until = max(self.cooldown_until, now + self.cfg['external_close_backoff'])
                events.append('ext_close_manual_block: backoff=%.0fs and wait blink off >=1.5s' % (
                    self.cfg['external_close_backoff']))

        # 4) 本插件拉起的画面：灯停够 close_delay 才延时关闭（带有限重试）
        if self.opened_by_us:
            if off_for >= self.cfg['close_delay'] and (now - self.last_close_attempt) >= 3.0:
                if self.close_retries < 3:
                    self.last_close_attempt = now
                    self.close_retries += 1
                    actions.append(('close', 'blink_off_%.0fs' % self.cfg['close_delay']))
                else:
                    self.opened_by_us = False
                    self.cooldown_until = max(self.cooldown_until, now + 5.0)
                    events.append('auto_close_giveup_after_3_tries')

        # 5) 自动开启条件
        if not self.opened_by_us and pstate == 'notActive':
            dir_ok = (last_val == 3 and self.cfg['allow_hazard']) or (last_val in (1, 2))
            spd_ok = (speed is not None and speed <= self.cfg['open_speed'])
            guard_ok = (
                blink_recent
                and (now - self.started_mono) >= 2.0
                and dir_ok
                and spd_ok
                and not self.speed_locked_out
                and not self.block_until_blink_off
                and now >= self.cooldown_until
                and (now - self.last_open_attempt) >= 3.0
            )
            if guard_ok:
                self.last_open_attempt = now
                self.close_retries = 0
                if last_val == 2:
                    actions.append(('open', 'right', self.cfg['right_view'], speed, self.cfg['right_vps_mode']))
                else:
                    # 左转向(1)默认映射左视图；双闪开启 allow_hazard 时默认映射左视图
                    actions.append(('open', 'left', self.cfg['left_view'], speed, self.cfg['left_vps_mode']))
        return events, actions

    def on_open_result(self, ok, now, note=''):
        if ok:
            self.opened_by_us = True
            self.fail_streak = 0
            self.cooldown_until = now + 0.5
            self.open_count += 1
            return 'open_ok %s' % note
        self.opened_by_us = False
        self.fail_streak += 1
        backoff = min(5.0 * (2 ** min(self.fail_streak - 1, 4)), 60.0)
        self.cooldown_until = now + backoff
        if self.fail_streak >= 5:
            self.block_until_blink_off = True
        return 'open_fail streak=%d backoff=%.0fs %s' % (self.fail_streak, backoff, note)

    def on_close_result(self, ok, now, note=''):
        if ok:
            self.opened_by_us = False
            self.close_count += 1
            self.cooldown_until = max(self.cooldown_until, now + 0.3)
            return 'auto_close_ok %s' % note
        return 'auto_close_fail(retry_%d) %s' % (self.close_retries, note)


class CarLifeMonitor:
    """只读 displaymanagement 判断 CarLife/投屏是否在可见前台画面里。
    绝不 attach HMI、不写显示布局；只给日志与 /state 提供开关 360 前后的对照事实。
    """

    def __init__(self):
        self.disp_id = None
        self.last_poll = 0.0
        self.visible = None
        self.names = []

    @staticmethod
    def extract_visible_names(obj):
        if not isinstance(obj, dict):
            return None
        arr = obj.get('currentVisibleSurfaces')
        if not isinstance(arr, list):
            return None
        names = []
        for it in arr:
            if isinstance(it, dict) and isinstance(it.get('name'), str):
                names.append(it['name'])
        return names

    def is_carlife(names):
        if names is None:
            return None
        return any(n in PROJECTION_SURFACES for n in names)

    def poll(self, force=False):
        now = time.monotonic()
        if not force and now - self.last_poll < 1.0:
            return self.visible
        self.last_poll = now
        try:
            if not self.disp_id:
                st, j, _ = http_json(DM_HOST, DM_PORT, 'GET', '/displaymanagement/displays/', timeout=0.8)
                arr = (j or {}).get('data') if isinstance(j, dict) else None
                chosen = None
                if st == 200 and isinstance(arr, list) and arr:
                    for it in arr:
                        if isinstance(it, dict) and it.get('name') == 'abt':
                            chosen = it
                            break
                    if chosen is None and isinstance(arr[0], dict):
                        chosen = arr[0]
                if chosen:
                    self.disp_id = chosen.get('id')
            if not self.disp_id:
                return self.visible
            st, j, _ = http_json(DM_HOST, DM_PORT, 'GET', '/displaymanagement/displays/%s' % self.disp_id, timeout=0.8)
            names = self.extract_visible_names((j or {}).get('data') if isinstance(j, dict) else None)
            if names is not None:
                self.names = names
                self.visible = self.is_carlife(names)
        except Exception:
            pass
        return self.visible


def run_daemon():
    os.makedirs(STATE_DIR, exist_ok=True)
    lock_fd = os.open(LOCK_PATH, os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        log_line('main', 'single_instance_lock_busy: exit')
        os.close(lock_fd)
        return 0

    cfg_cache = {'mtime': -1.0, 'cfg': clamp_cfg({})}
    try:
        st = os.stat(CFG_PATH)
        with open(CFG_PATH, encoding='utf-8') as f:
            cfg_cache['cfg'] = clamp_cfg(json.load(f))
        cfg_cache['mtime'] = st.st_mtime
    except Exception as e:
        log_line('cfg', 'use_default_cfg: %s' % e)

    cfg = cfg_cache['cfg']
    dec = Decider(cfg, now0=time.monotonic())
    stop_ev = threading.Event()

    def _on_sig(signum, _frame):
        stop_ev.set()

    signal.signal(signal.SIGTERM, _on_sig)
    signal.signal(signal.SIGINT, _on_sig)

    park = ParkingClient()
    park.get_sys_state()
    sampler = BlinkSampler(stop_ev)
    smon = SpeedMonitor(stop_ev)
    sampler.start()
    smon.start()

    health_state = {
        'version': VERSION,
        'blink_ok': False,
        'speed': None,
        'pstate': None,
        'restr': None,
        'pstate_reachable': False,
        'last_open_vps': None,
        'last_open_mode': 'noMode',
        'carlife_visible': None,
        'carlife_before_open': None,
        'carlife_after_close': None,
        'view_avail_vps': None,
        'ecu_views': None,
        'last_event': '',
        'last_event_ts': 0.0,
    }
    cmon = CarLifeMonitor()

    # 本地只读健康接口（只绑 127.0.0.1，没有任何写接口）
    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            p = urlsplit(self.path).path
            if p not in ('/health', '/state'):
                self.send_response(404)
                self.end_headers()
                return
            now = time.monotonic()
            d = dec.status_dict()
            body_obj = {
                'ok': bool(health_state['blink_ok'] and health_state['pstate_reachable']),
                'version': VERSION,
                'pid': os.getpid(),
                'blink_ok': health_state['blink_ok'],
                'speed': health_state['speed'],
                'parkingState': health_state['pstate'],
                'parkingReachable': health_state['pstate_reachable'],
                'uptime_sec': round(now - dec.started_mono, 1),
                'cooldown_remaining_sec': max(0.0, round(dec.cooldown_until - now, 1)),
                'config': cfg_cache['cfg'],
                'last_open_vps': health_state['last_open_vps'],
                'last_open_mode': health_state['last_open_mode'],
                'carlife_visible': health_state['carlife_visible'],
                'carlife_before_open': health_state['carlife_before_open'],
                'carlife_after_close': health_state['carlife_after_close'],
                'view_avail_vps': health_state['view_avail_vps'],
                'ecu_views': health_state['ecu_views'],
                'last_event': health_state['last_event'],
                'state': d,
            }
            raw = json.dumps(body_obj, ensure_ascii=False).encode('utf-8')
            self.send_response(200)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Content-Length', str(len(raw)))
            self.end_headers()
            try:
                self.wfile.write(raw)
            except Exception:
                pass

    class ThreadHTTPServer(http.server.ThreadingHTTPServer):
        daemon_threads = True
        allow_reuse_address = True

    try:
        srv = ThreadHTTPServer(('127.0.0.1', cfg['health_port']), Handler)
        threading.Thread(target=srv.serve_forever, daemon=True, name='health-http').start()
    except Exception as e:
        srv = None
        log_line('health', 'http_listen_failed: %s' % e)

    log_line('start', 'turn360-blink %s pid=%d cfg=%s' % (VERSION, os.getpid(), json.dumps(cfg_cache['cfg'], ensure_ascii=False)))

    last_status_write = 0.0
    last_diag_read = 0.0
    last_loop_err_log = 0.0
    consecutive_fatal = 0

    try:
        while not stop_ev.is_set():
            try:
                now = time.monotonic()
                # 5 秒热加载 config.json（保留当前状态机状态）
                if now - getattr(cfg_cache, 'last_check', 0.0) >= 5.0:
                    cfg_cache['last_check'] = now
                    try:
                        mt = os.stat(CFG_PATH).st_mtime
                        if mt != cfg_cache['mtime']:
                            with open(CFG_PATH, encoding='utf-8') as f:
                                new_cfg = clamp_cfg(json.load(f))
                            cfg_cache['cfg'] = new_cfg
                            cfg_cache['mtime'] = mt
                            dec.cfg = new_cfg
                            log_line('cfg', 'reload: %s' % json.dumps(new_cfg, ensure_ascii=False))
                    except Exception:
                        pass

                ps, restr, _ = park.get_sys_state()
                if dec.cfg.get('carlife_probe', True):
                    health_state['carlife_visible'] = cmon.poll()
                if now - last_diag_read >= 5.0:
                    last_diag_read = now
                    va_vps, _ = park.get_view_availabilities()
                    if va_vps is not None:
                        health_state['view_avail_vps'] = va_vps
                    ev = park.get_ecu_views()
                    if ev is not None:
                        health_state['ecu_views'] = ev
                binfo = sampler.snapshot()
                spd = smon.fresh()
                health_state['blink_ok'] = binfo['ok']
                health_state['speed'] = spd
                health_state['pstate'] = ps
                health_state['restr'] = restr
                health_state['pstate_reachable'] = (ps is not None)

                events, actions = dec.tick(now, binfo, spd, ps, restr)
                for ev in events:
                    health_state['last_event'] = ev
                    health_state['last_event_ts'] = time.time()
                    log_line('state', ev + ' (speed=%s pstate=%s)' % (spd, ps))

                for act in actions:
                    if stop_ev.is_set():
                        break
                    if act[0] == 'open':
                        _, direction, vps, sp_before = act[:4]
                        vps_mode = act[4] if len(act) > 4 else 'noMode'
                        # 二次即时车速/状态门控：网络发送前再确认一次，绝不盲开
                        sp_now = fetch_speed_kmh(timeout=0.6)
                        if sp_now is None or sp_now > dec.cfg['open_speed']:
                            dec.last_open_attempt = time.monotonic()
                            dec.cooldown_until = max(dec.cooldown_until, time.monotonic() + 2.0)
                            log_line('open', 'abort_speed_gate: speed_now=%s sp_before=%s' % (sp_now, sp_before))
                            continue
                        ps_now, _, _ = park.get_sys_state()
                        if ps_now != 'notActive':
                            dec.last_open_attempt = time.monotonic()
                            dec.cooldown_until = max(dec.cooldown_until, time.monotonic() + 2.0)
                            log_line('open', 'abort_pstate_gate: pstate_now=%s' % ps_now)
                            continue
                        health_state['last_open_vps'] = vps
                        health_state['last_open_mode'] = vps_mode
                        health_state['carlife_before_open'] = cmon.poll(force=True) if dec.cfg.get('carlife_probe', True) else None
                        ok, dinfo = park.open_with_view(
                            vps, mode=vps_mode,
                            settle=dec.cfg['view_settle_sec'],
                            after_active=dec.cfg['open_first_then_view'],
                            bird=dec.cfg['view_bird'],
                        )
                        ps_after = dinfo.get('state')
                        msg = dec.on_open_result(ok, time.monotonic(),
                                                 'dir=%s vps=%s mode=%s sys_http=%s vs_http=%s speed=%s state=%s' % (
                                                     direction, vps, vps_mode, dinfo.get('sys_http'), dinfo.get('vs_http'), sp_now, ps_after))
                        health_state['last_event'] = msg
                        health_state['last_event_ts'] = time.time()
                        log_line('open', msg)
                    elif act[0] == 'close':
                        reason = act[1]
                        s_ok, s_http = park.set_parking_state('notActive')
                        ok = False
                        ps_after = None
                        if s_ok:
                            ok, ps_after = park.wait_state(False, timeout=2.5)
                        msg = dec.on_close_result(ok, time.monotonic(),
                                                  'reason=%s http=%s state=%s' % (reason, s_http, ps_after))
                        if ok and dec.cfg.get('carlife_probe', True):
                            health_state['carlife_after_close'] = cmon.poll(force=True)
                            log_line('carlife', 'before_open=%s after_close=%s (只读检测，CarLife 画面可见时由 CarLife 自身插件恢复全屏)' % (
                                health_state['carlife_before_open'], health_state['carlife_after_close']))
                        health_state['last_event'] = msg
                        health_state['last_event_ts'] = time.time()
                        log_line('close', msg)

                if time.monotonic() - last_status_write >= 2.0:
                    last_status_write = time.monotonic()
                    snap = {
                        'ts': time.time(),
                        'version': VERSION,
                        'pid': os.getpid(),
                        'parkingState': health_state['pstate'],
                        'speed': health_state['speed'],
                        'blink_ok': health_state['blink_ok'],
                        'last_nonzero_val': binfo.get('last_nonzero_val'),
                        'last_open_vps': health_state['last_open_vps'],
                        'last_open_mode': health_state['last_open_mode'],
                        'carlife_before_open': health_state['carlife_before_open'],
                        'carlife_after_close': health_state['carlife_after_close'],
                        'config': dec.cfg,
                    }
                    snap.update(dec.status_dict())
                    tmp_p = '%s.%d.tmp' % (STATUS_PATH, os.getpid())
                    try:
                        with open(tmp_p, 'w', encoding='utf-8') as f:
                            json.dump(snap, f, ensure_ascii=False)
                        os.replace(tmp_p, STATUS_PATH)
                    except Exception:
                        pass

                consecutive_fatal = 0
                stop_ev.wait(0.1)
            except Exception as e:
                consecutive_fatal += 1
                t_err = time.monotonic()
                if t_err - last_loop_err_log >= 5.0:
                    last_loop_err_log = t_err
                    log_line('loop_err', '%s (consecutive=%d)' % (e, consecutive_fatal))
                if consecutive_fatal >= 50:
                    log_line('fatal', 'too_many_consecutive_loop_errors: %d, exit for framework backoff' % consecutive_fatal)
                    return 1
                stop_ev.wait(1.0)
    finally:
        stop_ev.set()
        try:
            if dec.opened_by_us:
                ok, code = park.set_parking_state('notActive')
                log_line('exit', 'sigterm_close_own_view: http=%s ok=%s' % (code, ok))
        except Exception as e:
            log_line('exit', 'close_err: %s' % e)
        if srv is not None:
            try:
                srv.shutdown()
            except Exception:
                pass
        log_line('exit', 'turn360-blink stopped cleanly')
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_UN)
            os.close(lock_fd)
        except Exception:
            pass
    return 0


# ======================================================================
# 离线自检：不碰车机接口、不写任何文件，只验证状态机与静态安全红线
# ======================================================================
class _Sim:
    """状态机仿真器：last_on 只在 on=True 时推进，模拟真实最后一次打灯相位时刻。"""

    def __init__(self, cfg_override=None):
        cfg = dict(DEFAULT_CFG)
        if cfg_override:
            cfg.update(cfg_override)
        self.d = Decider(clamp_cfg(cfg), now0=0.0)
        self.last_on = -100.0
        self.val = 1

    def step(self, t, on, sp, ps=None, restr=None, val=None, open_ok=True, close_ok=True):
        if on:
            self.last_on = t
        if val is not None:
            self.val = val
        state = ps if ps is not None else ('activeNormal' if self.d.opened_by_us else 'notActive')
        bi = {'last_nonzero_mono': self.last_on, 'last_nonzero_val': self.val, 'ok': True}
        _, acts = self.d.tick(t, bi, sp, state, restr)
        no = sum(1 for a in acts if a[0] == 'open')
        nc = sum(1 for a in acts if a[0] == 'close')
        for a in acts:
            if a[0] == 'open':
                self.d.on_open_result(open_ok, t)
            elif a[0] == 'close':
                self.d.on_close_result(close_ok, t)
        return no, nc, acts


def run_selftest():
    import ast

    results = []

    def check(name, cond):
        results.append((name, bool(cond)))
        print('%s %s' % ('PASS' if cond else 'FAIL', name))

    # 1) 低速左转向只弹一次；停灯 9.5s 不关，满 10s 关一次且不再复关
    s = _Sim()
    opens = closes = early_closes = 0
    for i in range(400):  # t=0..20s
        t = i * 0.05
        o, c, _ = s.step(t, on=(t < 5.0), sp=5.0)
        opens += o
        closes += c
        if t < 14.9 and c > 0:
            early_closes += 1
    check('1a 低速左转向只弹1次', opens == 1)
    check('1b 停灯未满10秒不提前关', early_closes == 0)
    check('1c 停灯满10秒后自动关1次且不复关', closes == 1 and not s.d.opened_by_us)

    # 2) 车速未知(None)与车速>14 时绝不开
    for sp in (None, 14.01, 17.02, 45.0, 80.0):
        s = _Sim()
        cnt = 0
        for i in range(200):
            cnt += s.step(5.0 + i * 0.05, True, sp, ps='notActive', restr='SPEED' if sp else None, val=2)[0]
        check('2 车速=%s 不自动开' % sp, cnt == 0)

    # 3) 被 17.02 km/h SPEED 锁打掉 -> 锁存，15 km/h 打灯不重开，降到 <=10 km/h 恢复弹1次
    s = _Sim()
    s.step(5.0, True, 10.0)
    r15 = 0
    for i in range(400):
        r15 += s.step(5.5 + i * 0.05, True, 15.0, ps='notActive', restr='SPEED')[0]
    check('3a 速度锁打掉后15km/h持续打灯不反复重开', r15 == 0 and s.d.speed_locked_out)
    s.step(25.5, True, 10.5, ps='notActive')
    still_latched = s.d.speed_locked_out
    r9 = 0
    for i in range(100):
        r9 += s.step(26.0 + i * 0.05, True, 9.0)[0]
    check('3b 10.5km/h仍锁存、降到9km/h后恢复弹1次', still_latched and r9 == 1 and not s.d.speed_locked_out and s.d.opened_by_us)

    # 4) 用户手动关掉（0 km/h restr=None）：不立刻抢开；等灯灭 >=1.5s 后再打灯才开
    s = _Sim()
    s.step(5.0, True, 0.0)
    s.step(6.0, True, 0.0, ps='notActive')
    check('4a 外部关闭瞬间产生退避标记', s.d.block_until_blink_off and not s.d.opened_by_us)
    grab = 0
    for i in range(300):
        grab += s.step(6.1 + i * 0.05, True, 0.0, ps='notActive')[0]
    check('4b 一直打灯时15秒退避后仍不抢开', grab == 0)
    for i in range(40):
        s.step(22.0 + i * 0.05, False, 0.0, ps='notActive')
    check('4c 灯灭满1.5s后封锁解除', not s.d.block_until_blink_off)
    reopened = 0
    for i in range(20):
        reopened += s.step(24.0 + i * 0.05, True, 0.0)[0]
    check('4d 新一次打灯正常再弹1次', reopened == 1 and s.d.opened_by_us)
    # 4e 左转完刚关掉，马上打右转：不等15s退避/不等灯灭1.5s，立即重新弹
    s = _Sim()
    s.step(5.0, True, 0.0, val=1)
    s.step(6.0, True, 0.0, ps='notActive', val=1)
    opp = 0
    for i in range(10):
        opp += s.step(6.1 + i * 0.05, True, 0.0, ps=('notActive' if i == 0 else None), val=2)[0]
    check('4e 左转后马上打右转立即重新弹', opp == 1 and s.d.opened_by_us and not s.d.block_until_blink_off)

    # 5) 用户手动开的 360 全程不被插件关、也不重复请求开
    s = _Sim()
    touched = []
    for i in range(400):
        _, _, acts = s.step(5.0 + i * 0.05, on=(i < 100), sp=0.0, ps='activeNormal')
        touched.extend(acts)
    check('5 用户手动开的360插件完全不碰', touched == [] and not s.d.opened_by_us)

    # 6) 双闪默认不开；allow_hazard=true 时可弹
    s0 = _Sim()
    h0 = sum(s0.step(5.0 + i * 0.05, True, 0.0, ps='notActive', val=3)[0] for i in range(200))
    s1 = _Sim({'allow_hazard': True})
    h1 = sum(s1.step(5.0 + i * 0.05, True, 0.0, ps='notActive', val=3)[0] for i in range(200))
    check('6 双闪默认不弹、配置开启后可弹', h0 == 0 and h1 == 1)

    # 7) 接口连续失败指数退避 + 5 次失败需等灯灭
    s = _Sim()
    times = []
    for i in range(4000):
        t = 5.0 + i * 0.05
        _, acts = s.d.tick(t, {'last_nonzero_mono': t, 'last_nonzero_val': 1, 'ok': True}, 0.0, 'notActive', None)
        for a in acts:
            if a[0] == 'open':
                times.append(t)
                s.d.on_open_result(False, t)
    gaps = [round(times[i + 1] - times[i], 1) for i in range(len(times) - 1)]
    check('7a 连续失败退避 5/10/20/40 递增', len(times) >= 5 and gaps[:4] == [5.0, 10.0, 20.0, 40.0])
    check('7b 连续失败>=5后等待本轮灯灭不再试', len(times) <= 10)

    # 8) 泊车状态读不到(None)时冻结动作（不盲关不盲开）
    d = Decider(clamp_cfg({}), now0=0.0)
    d.on_open_result(True, 5.0)
    _, acts = d.tick(100.0, {'last_nonzero_mono': 0.0, 'last_nonzero_val': 1, 'ok': True}, 0.0, None, None)
    check('8 泊车状态读不到时不盲发关指令', acts == [] and d.opened_by_us)

    # 9) 右转向视角/模式热配置与非法值收敛（1.1.0）
    sr = _Sim({'right_view': 'sideViewBoth', 'right_vps_mode': 'crossing'})
    s_view = None
    for i in range(200):
        _, _, acts = sr.step(5.0 + i * 0.05, True, 0.0, ps='notActive', val=2)
        for a in acts:
            if a[0] == 'open':
                s_view = a
                break
        if s_view:
            break
    check('10a 右转向视角与vpsMode按config生效', s_view is not None and s_view[2] == 'sideViewBoth' and s_view[4] == 'crossing')
    cc = clamp_cfg({'right_view': 'notAView', 'left_view': 'frontView', 'right_vps_mode': 'badMode', 'view_bird': 'nothing', 'view_settle_sec': 99})
    check('10b 非法视角/模式/鸟瞰回落默认且合法值保留、settle收敛', cc['right_view'] == 'frontView' and cc['left_view'] == 'frontView' and cc['left_vps_mode'] == 'bumperProtection' and cc['right_vps_mode'] == 'bumperProtection' and cc['view_bird'] == '2D_BirdView' and cc['view_settle_sec'] == 2.0)

    # 11) CarLife 前台画面只读解析（与 CarLife 插件 watch.sh 同一判定口径）
    cl_yes = CarLifeMonitor.extract_visible_names({'currentVisibleSurfaces': [{'name': 'carlife'}]})
    cl_no = CarLifeMonitor.extract_visible_names({'currentVisibleSurfaces': [{'name': 'parkAssist360'}]})
    check('11 CarLife前台解析准确且不碰布局', cl_yes == ['carlife'] and CarLifeMonitor.is_carlife(cl_yes) is True and CarLifeMonitor.is_carlife(cl_no) is False)

    # 12) AST 静态红线审计
    raw_self = open(os.path.abspath(__file__), encoding='utf-8').read()
    tree = ast.parse(raw_self)
    assigns = {}
    imported = set()
    bad_calls = []
    def resolve_const(node):
        if isinstance(node, ast.Constant):
            return node.value
        if isinstance(node, ast.Name) and node.id in assigns:
            return assigns[node.id]
        if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
            a, b = resolve_const(node.left), resolve_const(node.right)
            return a + b if isinstance(a, str) and isinstance(b, str) else None
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and node.func.attr == 'join':
            parts = [resolve_const(a) for a in node.args]
            return os.path.join(*parts) if parts and all(isinstance(x, str) for x in parts) else None
        return None

    for node in tree.body:
        if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
            v = resolve_const(node.value)
            if v is not None:
                assigns[node.targets[0].id] = v
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for n in node.names:
                imported.add(n.name.split('.')[0])
        elif isinstance(node, ast.ImportFrom) and node.module:
            imported.add(node.module.split('.')[0])
        elif isinstance(node, ast.Call):
            f = node.func
            if isinstance(f, ast.Attribute) and isinstance(f.value, ast.Name):
                if f.value.id == 'os' and (f.attr in ('system', 'popen', 'kill', 'killpg') or f.attr.startswith('exec')):
                    bad_calls.append('os.' + f.attr)
            elif isinstance(f, ast.Name) and f.id in ('eval', 'exec'):
                bad_calls.append(f.id)
    path_consts = {k: assigns.get(k) for k in ('STATE_DIR', 'LOG_PATH', 'STATUS_PATH', 'LOCK_PATH', 'CFG_PATH')}
    all_data_paths = all(isinstance(v, str) and v.startswith('/data/idboss/') for v in path_consts.values())
    check('9a 未引入 subprocess，零 os.system/kill/eval/exec 调用', 'subprocess' not in imported and not bad_calls)
    check('9b 所有落盘常量严格位于 /data/idboss 下且无常量指向系统临时目录', all_data_paths)
    check('9c 泊车写操作主机常量固定为本机回环 ::1、车速源固定', assigns.get('PARK_HOST') == '::1' and assigns.get('PARK_PORT') == 49666 and assigns.get('SPEED_HOST') == 'fd53:7cb8:383:3::73')
    check('9d 全文件无系统临时目录拼接写入', (chr(47) + 'tmp' + chr(47)) not in raw_self)

    passed = sum(1 for _, ok in results if ok)
    print('SELFTEST %d/%d passed' % (passed, len(results)))
    return 0 if passed == len(results) else 1


if __name__ == '__main__':
    if '--selftest' in sys.argv:
        sys.exit(run_selftest())
    sys.exit(run_daemon())
