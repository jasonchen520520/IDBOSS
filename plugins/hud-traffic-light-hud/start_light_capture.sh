#!/bin/sh
# 0.1.12：截图只走内存盘 /dev/shm，每帧用完即删，日志限 200KB 自动轮转。
[ -x /data/local/hud/light_capture ] || exit 0
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null; done
# 清掉所有可能残留的截图（含崩溃/kill -9 留下的）
rm -f /dev/shm/hud_light_cap* /dev/shm/hud_cap_*
LOG=/data/local/hud/light_capture.log
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 204800 ]; then
  tail -c 20000 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"
fi
HUD_CAPTURE_DEBUG="${HUD_CAPTURE_DEBUG:-0}"
export HUD_CAPTURE_DEBUG
nohup /data/local/hud/light_capture >>"$LOG" 2>&1 &
