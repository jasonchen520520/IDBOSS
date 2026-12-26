#!/bin/sh
# 清理 HUD 运行期临时缓存/截图/过大日志；不删正在用的 /dev/shm/hud_rect.bin，不动设置文件。
rm -f /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock
rm -f /tmp/hud_light_cap.png /tmp/hud_light_cap.png.tmp
rm -f /tmp/hud_trace.log /tmp/hud_perf.log /tmp/hud_calls.log
rm -f /tmp/light_frame.bin /tmp/light_frame.bin.tmp
rm -f /tmp/l.json /tmp/hud_rect.bin.tmp /dev/shm/hud_rect.bin.tmp
for f in /data/local/hud/hud.log /data/local/hud/light_capture.log /tmp/hud_daemon.log /tmp/hud_nav.log /tmp/light_capture.log; do
  if [ -f "$f" ]; then
    size=$(wc -c <"$f" 2>/dev/null || echo 0)
    if [ "$size" -gt 524288 ]; then
      tail -200 "$f" >"$f.tmp" 2>/dev/null && mv -f "$f.tmp" "$f"
    fi
  fi
done
# 只保留最近 2 个安装备份目录、1 个旧二进制，避免一次次装包把 /data 堆满
ls -1d /data/local/hud/backup_* 2>/dev/null | sort | head -n -2 | while read -r d; do rm -rf "$d"; done
ls -1 /data/local/hud/hud/hud_daemon.bak_* 2>/dev/null | sort | head -n -1 | while read -r f; do rm -f "$f"; done
ls -1 /data/local/hud/light_capture.bak_* 2>/dev/null | sort | head -n -1 | while read -r f; do rm -f "$f"; done
exit 0
