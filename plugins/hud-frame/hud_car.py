#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""车机端 HUD 执行器（上车跑这个）

两种模式：
  probe  只读探测：扫本机 VIWI 各服务，打印能拿到的字段，不改任何东西
  run    实时运行：读车速/转向灯/挡位/歌名/导航，画到 HUD

输出：
  1) /dev/shm/hud_rect.bin   —— 矩形帧通道（已实测格式，只能色块/箭头/像素字）
  2) /data/idboss/hud/latest.png —— 完整画面（等纹理通道打通后才有用）

安全：只写 /dev/shm 和 /data/idboss，不动原厂任何文件；Ctrl-C 即停；
       rm /dev/shm/hud_rect.bin 立刻回原厂画面。
"""
import os, sys, json, time, subprocess, math

FRAME = "/dev/shm/hud_rect.bin"
OUTDIR = "/data/idboss/hud"
W, H = 1120, 780

# 实测/文档里出现过的服务端口
PORTS = [49666, 49533, 49500, 49501, 49502, 49600, 49602, 49531]
SERVICES = ["car", "smartphoneintegration", "navigation", "simplenavigation",
            "externalguidance", "guidance", "navdata"]


def curl(url, t=3):
    try:
        r = subprocess.run(["curl", "-s", "--max-time", str(t), url],
                           capture_output=True, text=True)
        return r.stdout.strip()
    except Exception:
        return ""


def jget(url):
    s = curl(url)
    if not s:
        return None
    try:
        return json.loads(s)
    except Exception:
        return s


def probe():
    print("== 服务探测（只读）==")
    for p in PORTS:
        base = f"http://[::1]:{p}"
        root = curl(base + "/", 2)
        if root:
            print(f"\n[{p}] {root[:180]}")
            for svc in SERVICES:
                s = curl(f"{base}/{svc}/")
                if s:
                    print(f"  /{svc}/ -> {s[:220]}")
    print("\n== 重点字段 ==")
    for url in ["/car/speed/", "/car/drivingstates/", "/car/gearboxes/",
                "/car/environments/", "/smartphoneintegration/playbackItems/",
                "/externalguidance/drivingContexts/"]:
        for p in (49666, 49533):
            v = curl(f"http://[::1]:{p}{url}")
            if v:
                print(f"[{p}]{url} -> {v[:300]}")


# ---------- 矩形帧通道（第一阶段：只画几何） ----------
def write_rects(rects):
    """rects: [(x,y,w,h,r,g,b,a), ...]"""
    data = bytearray()
    data += b"HUDR"
    data += (int(time.time()) & 0xFFFFFFFF).to_bytes(4, "little")
    data += len(rects).to_bytes(4, "little")
    for r in rects:
        for v in r[:4]:
            data += int(v).to_bytes(4, "little", signed=True)
        for v in r[4:]:
            data += int(v).to_bytes(1, "little", signed=False)
    tmp = FRAME + ".tmp"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, FRAME)


def arrow_rects(cx, cy, kind):
    """用矩形拼箭头：直行/左/右"""
    q = (150, 225, 255, 255)
    if kind == "straight":
        return [(cx - 40, cy - 70, 80, 80, *q), (cx - 14, cy - 70, 28, 150, *q)]
    if kind == "left":
        return [(cx - 90, cy - 18, 120, 36, *q), (cx - 130, cy - 50, 46, 100, *q)]
    return [(cx - 30, cy - 18, 120, 36, *q), (cx + 84, cy - 50, 46, 100, *q)]


def read_state():
    """读一次真实状态；字段名以 probe 输出为准，这里按常见命名兜底"""
    st = {"speed": 0, "turn": None, "gear": "D", "title": "", "dist": 0}
    for p in (49666, 49533):
        v = jget(f"http://[::1]:{p}/car/speed/")
        if v and isinstance(v, dict):
            for k in ("speed", "value", "currentSpeed"):
                if k in v and isinstance(v[k], (int, float)):
                    st["speed"] = int(v[k]); break
        v = jget(f"http://[::1]:{p}/car/drivingstates/")
        if v and isinstance(v, dict):
            for k, val in v.items():
                if "blink" in k.lower() or "turn" in k.lower():
                    st["turn"] = "left" if "left" in str(val).lower() else (
                        "right" if "right" in str(val).lower() else None)
        v = jget(f"http://[::1]:{p}/car/gearboxes/")
        if v and isinstance(v, dict):
            for k, val in v.items():
                if "gear" in k.lower():
                    st["gear"] = str(val)
        v = jget(f"http://[::1]:{p}/smartphoneintegration/playbackItems/")
        if v and isinstance(v, dict):
            for k, val in v.items():
                if "title" in k.lower() or "name" in k.lower():
                    st["title"] = str(val)[:24]
    return st


def run():
    os.makedirs(OUTDIR, exist_ok=True)
    print("HUD 运行中，Ctrl-C 停止；rm %s 立即回原厂" % FRAME)
    seq = 0
    while True:
        st = read_state()
        rects = []
        # 车速条：速度越高，条越长（几何表达，不用字）
        rects.append((60, 690, 320, 18, 40, 44, 50, 255))
        rects.append((60, 690, max(4, int(st["speed"] / 160 * 320)), 18, 150, 220, 255, 255))
        # 转向箭头
        if st["turn"]:
            k = "left" if st["turn"] == "left" else "right"
            rects += arrow_rects(560, 120, k)
        else:
            rects += arrow_rects(560, 120, "straight")
        # 挡位色块
        col = (120, 220, 140, 255) if st["gear"].upper().startswith("D") else (240, 170, 90, 255)
        rects.append((60, 640, 56, 40, *col))
        write_rects(rects)
        seq += 1
        if seq % 20 == 0:
            print(f"seq={seq} speed={st['speed']} turn={st['turn']} gear={st['gear']} title={st['title']}")
        time.sleep(0.25)


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "probe"
    if mode == "probe":
        probe()
    elif mode == "run":
        run()
    else:
        print("用法: hud_car.py probe|run")
