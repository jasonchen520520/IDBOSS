#!/bin/sh
# 只卸载红绿灯抓屏，不卸载歌词 HUD
set -e
HUD=/data/local/hud
if [ -x "$HUD/stop_light_capture.sh" ]; then "$HUD/stop_light_capture.sh" >/dev/null 2>&1 || true; fi
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f "$HUD/light_capture" "$HUD/start_light_capture.sh" "$HUD/stop_light_capture.sh"
rm -f /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock
curl -sS -X POST http://127.0.0.1:8100/light/off >/dev/null 2>&1 || true
# 从 start_hud.sh 去掉红绿灯拉起钩子（保留其余内容）
if [ -f "$HUD/start_hud.sh" ]; then
  awk 'BEGIN{skip=0} /if \[ -x \/data\/local\/hud\/start_light_capture.sh \]; then/{skip=1;next} skip==1 && /^fi$/{skip=0;next} skip==0{print}' "$HUD/start_hud.sh" > "$HUD/start_hud.sh.tmp" && cat "$HUD/start_hud.sh.tmp" > "$HUD/start_hud.sh"
  rm -f "$HUD/start_hud.sh.tmp"
fi
echo "LIGHT_REMOVED"