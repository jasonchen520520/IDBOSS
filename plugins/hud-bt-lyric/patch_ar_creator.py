#!/usr/bin/env python
# 从本车原厂 AR_Creator 生成“保留欢迎画面亮度”的补丁本体（4 字节 BL->NOP）。
# 只适配原厂 md5 745b9ccb4a0628ab386300a3afa5bbcc（ID.4 CROZZ 3001）。
# 用法：python patch_ar_creator.py /lge/app_ro/ar_creator/AR_Creator /data/local/hud/AR_Creator_realcar_keep_welcome_brightness
import sys, os

OFFSET = 917960  # 0xE01C8
OLD = b'\x54\xd4\x0d\x94'
NEW = b'\x1f\x20\x03\xd5'

def main():
    if len(sys.argv) != 3:
        sys.stderr.write('usage: patch_ar_creator.py <factory_AR_Creator> <output>\n')
        return 2
    src, dst = sys.argv[1], sys.argv[2]
    with open(src, 'rb') as f:
        data = bytearray(f.read())
    if len(data) < OFFSET + 4 or bytes(data[OFFSET:OFFSET+4]) != OLD:
        sys.stderr.write('FACTORY_MISMATCH: 原厂本体版本不符，拒绝打补丁\n')
        return 3
    data[OFFSET:OFFSET+4] = bytearray(NEW)
    tmp = dst + '.tmp'
    with open(tmp, 'wb') as f:
        f.write(bytes(data))
    os.rename(tmp, dst)
    os.chmod(dst, 0o755)
    sys.stdout.write('PATCH_OK %s\n' % dst)
    return 0

if __name__ == '__main__':
    sys.exit(main())
