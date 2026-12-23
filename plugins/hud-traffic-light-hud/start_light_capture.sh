#!/bin/sh
[ -x /data/local/hud/light_capture ] || exit 0
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null; done
rm -f /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock
nohup /data/local/hud/light_capture >>/data/local/hud/light_capture.log 2>&1 &