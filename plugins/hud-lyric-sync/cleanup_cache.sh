#!/bin/sh
# 清临时抓屏与过大的日志，避免长期运行占满 /tmp、/dev/shm 或 /data。
# 不删正在使用的 /dev/shm/hud_rect.bin，不动歌词、状态文件。
rm -f /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock
rm -f /tmp/hud_light_cap.png /tmp/hud_light_cap.png.tmp
rm -f /tmp/hud_trace.log /tmp/hud_perf.log /tmp/hud_calls.log
for f in /data/local/hud/hud.log /data/local/hud/light_capture.log /tmp/hud_daemon.log; do
  if [ -f "$f" ]; then
    size=$(wc -c < "$f" 2>/dev/null || echo 0)
    if [ "$size" -gt 1048576 ]; then
      : > "$f"
    fi
  fi
done
exit 0