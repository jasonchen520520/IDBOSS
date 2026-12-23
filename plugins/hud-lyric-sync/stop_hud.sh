#!/bin/sh
for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f /tmp/hud_daemon.pid /dev/shm/hud_rect.bin /dev/shm/hud_frame.bin
if [ -x /data/local/hud/stop_light_capture.sh ]; then
  /data/local/hud/stop_light_capture.sh
fi
[ -x /data/local/hud/cleanup_cache.sh ] && /data/local/hud/cleanup_cache.sh >/dev/null 2>&1