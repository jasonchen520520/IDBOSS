#!/bin/sh
# 清理 HUD 运行期临时缓存/截图/过大日志；不删正在用的 /dev/shm/hud_rect.bin，不动设置文件。
rm -f /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock
rm -f /tmp/hud_light_cap.png /tmp/hud_light_cap.png.tmp
rm -f /tmp/hud_trace.log /tmp/hud_perf.log /tmp/hud_calls.log
rm -f /dev/shm/hud_frame.bin /tmp/hud_frame.bin /dev/shm/hud_frame.bin.tmp /tmp/hud_frame.bin.tmp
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
# 0.2.5：车机不留调试垃圾（旧 diag/备份/原型/旧抓屏），只保留运行必需文件
rm -f /data/local/hud/diag*.sh /data/local/hud/clearshm.py /data/local/hud/dbg_red2.png /data/local/hud/wlprobe
rm -f /data/local/hud/*.bak* /data/local/hud/light_capture.bak.* /data/local/hud/light_capture.new
rm -f /data/local/hud/light_grab.sh /data/local/hud/light_hold.sh /data/local/hud/light_test.sh
rm -f /data/local/hud/restart_ar.sh /data/local/hud/restore_patched.sh /data/local/hud/start_backend.sh
rm -f /data/local/hud/libar_probe_*.so /data/local/hud/light_capture.log
rm -f /data/local/hud/hud/hud_daemon.bak_* /data/local/hud/hud/hud_daemon_v*_bak
rm -f /data/local/hud/hud/hud_daemon.py /data/local/hud/hud/json_shim.py /data/local/hud/hud/json_shim.pyc
rm -f /tmp/light_loop.pid /tmp/l.json /tmp/cap1.png
rm -rf /data/local/hud/backup_*
rm -rf /tmp/__pycache__ /data/local/hud/__pycache__
rm -f /tmp/bt_hud_lyric_v4.py /tmp/c.txt /tmp/cap.txt /dev/shm/screen.png /dev/shm/drmcap /dev/shm/hud_light_cap.png.lock
exit 0
