#!/bin/sh
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null; done
rm -f /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock
# 通知守护立即清掉屏幕上的灯
curl -sS -X POST http://127.0.0.1:8100/light/off >/dev/null 2>&1 || true