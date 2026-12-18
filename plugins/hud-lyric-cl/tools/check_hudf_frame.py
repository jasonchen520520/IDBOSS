# -*- coding: utf-8 -*-
"""HUDF 帧校验：规则按 hud_inject.c frame_refresh() 源码逐条对齐。
用法：python3 check_hudf_frame.py <frame.bin> [frame2.bin ...]
硬失败(FAIL)：魔数/尺寸超限/像素长度不符；警告(WARN)：不影响上车。
退出码 0=全过 1=有硬失败。
注入库真实规则（hud_inject.c BUILD55）：
  1. magic 必须 "HUD1"，memcmp 不符直接丢弃；
  2. w、h 非零且 <=4096（不要求 1120x780，任意尺寸按 min 比例居中缩放）；
  3. seq 与上一帧相同则跳过（我们每帧递增，这里只查非零）；
  4. 像素字节 = stride * h（不是 w*h*4！stride 以头为准）；
  5. 格式 RGBA8888（GL_RGBA / GL_UNSIGNED_BYTE，0x1908/0x1401）；
  6. HUDR 矩形通道有内容时 HUDF 永远不画 -> hud_rect.bin 必须空。
"""
import struct, sys, os

MAX_DIM = 4096
HEADER = 20


def check(path):
    """返回 (hard[], warn[], seq, w, h, size)；hard 非空即 FAIL。"""
    hard, warn = [], []
    seq = w = h = "?"
    size = os.path.getsize(path) if os.path.isfile(path) else 0
    if not os.path.isfile(path):
        return ["文件不存在"], warn, seq, w, h, size
    raw = open(path, "rb").read()
    if len(raw) < HEADER:
        return ["文件太短（<20字节），不是HUDF帧"], warn, seq, w, h, size
    magic = raw[:4]
    if magic == b"HUDR":
        return ["这是矩形帧HUDR，不是位图HUDF（歌词应走HUDF）"], warn, seq, w, h, size
    if magic != b"HUD1":
        return ["魔数错：%r（应 HUD1）" % magic], warn, seq, w, h, size
    seq, w, h, stride = struct.unpack("<IIII", raw[4:HEADER])
    body = len(raw) - HEADER
    expect_body = stride * h
    if w == 0 or h == 0 or w > MAX_DIM or h > MAX_DIM:
        hard.append("尺寸 %dx%d（要求非零且<=%d）" % (w, h, MAX_DIM))
    if body != expect_body:
        hard.append("像素字节 %d（按头 stride*h 应 %d，差%d）" % (body, expect_body, expect_body - body))
    if seq == 0:
        warn.append("seq=0（注入库只跳重复seq，不报错，但建议从1递增）")
    if w != 1120 or h != 780:
        warn.append("非标准画布 %dx%d（注入库接受，会按比例居中缩放）" % (w, h))
    if stride != w * 4:
        warn.append("stride=%d（非 w*4=%d，注入库按头stride读，能过但不常规）" % (stride, w * 4))
    return hard, warn, seq, w, h, size


def main():
    if len(sys.argv) < 2:
        print("用法: python3 check_hudf_frame.py <frame.bin> [frame2.bin ...]")
        return 1
    bad = 0
    for p in sys.argv[1:]:
        hard, warn, seq, w, h, size = check(p)
        if hard:
            bad += 1
            print("FAIL %s" % p)
            for i in hard:
                print("    - " + i)
        else:
            print("PASS %s  seq=%s %sx%s %dB" % (p, seq, w, h, size))
        for i in warn:
            print("    ~ " + i)
    print("----")
    print("全过" if bad == 0 else "%d 个硬失败" % bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
