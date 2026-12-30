#!/bin/sh
rm -f /dev/shm/hud_frame.bin /tmp/hud_frame.bin
# 先清屏再停后台；不删帧文件（探针仍映射旧内存，删了会挂住最后一句）。
curl -s --max-time 2 -X POST http://127.0.0.1:8100/off >/dev/null 2>&1 || true
for p in /proc/[0-9]*; do [ -r "$p/cmdline" ] && tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "hud_watcher.sh" && kill "${p#/proc/}" 2>/dev/null || true; done
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] && tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && kill "${p#/proc/}" 2>/dev/null || true
done
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null || true; done
for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f /tmp/hud_daemon.pid
if [ -x /data/local/hud/stop_light_capture.sh ]; then
  /data/local/hud/stop_light_capture.sh
fi
[ -x /data/local/hud/cleanup_cache.sh ] && /data/local/hud/cleanup_cache.sh >/dev/null 2>&1
