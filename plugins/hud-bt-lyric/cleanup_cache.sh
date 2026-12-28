#!/bin/sh
# 清理 HUD 运行期临时缓存/截图/过大日志；不删正在用的 /dev/shm/hud_rect.bin，不动设置文件。
# 红绿灯抓屏已移除：顺手清掉旧抓屏残留；任何歌词正文不写日志、不落盘。
rm -f /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock
rm -f /dev/shm/hud_cap_* /dev/shm/shmcap /dev/shm/sem.semcap /dev/shm/drmcap
rm -f /tmp/hud_light_cap.png /tmp/hud_light_cap.png.tmp /tmp/light_frame.bin /tmp/light_frame.bin.tmp
rm -f /tmp/hud_trace.log /tmp/hud_perf.log /tmp/hud_calls.log
rm -f /tmp/l.json /tmp/hud_rect.bin.tmp /dev/shm/hud_rect.bin.tmp /tmp/bt_hud_lyric.pid
rm -rf /data/local/hud/__pycache__
for f in /data/local/hud/hud.log /data/local/hud/bt_hud_lyric.log /data/local/hud/bt_watcher.log /data/local/hud/carlife_watcher.log /data/local/hud/hud_watcher.log /data/local/hud/light_capture.log /tmp/hud_daemon.log /tmp/hud_nav.log /tmp/light_capture.log; do
  if [ -f "$f" ]; then
    size=$(wc -c <"$f" 2>/dev/null || echo 0)
    if [ "$size" -gt 131072 ]; then
      tail -c 32768 "$f" >"$f.tmp" 2>/dev/null && mv -f "$f.tmp" "$f"
    fi
  fi
done
# 车机不留调试垃圾（旧 diag/备份/原型/旧抓屏/临时探针），只保留运行必需文件
rm -f /data/local/hud/diag*.sh /data/local/hud/clearshm.py /data/local/hud/dbg_red2.png /data/local/hud/wlprobe
rm -f /data/local/hud/*.bak* /data/local/hud/light_capture.bak.* /data/local/hud/light_capture.new
rm -f /data/local/hud/light_grab.sh /data/local/hud/light_hold.sh /data/local/hud/light_test.sh
rm -f /data/local/hud/restart_ar.sh /data/local/hud/restore_patched.sh /data/local/hud/start_backend.sh
rm -f /data/local/hud/libar_probe_*.so /data/local/hud/light_capture.log
rm -f /data/local/hud/bt_probe*.py /data/local/hud/bt_diag.sh /data/local/hud/bt_lyric_push.py
rm -f /data/local/hud/hud/hud_daemon.bak_* /data/local/hud/hud/hud_daemon_v*_bak
rm -f /data/local/hud/hud/hud_daemon.py /data/local/hud/hud/json_shim.py /data/local/hud/hud/json_shim.pyc
rm -f /tmp/light_loop.pid /tmp/l.json /tmp/cap1.png
rm -rf /data/local/hud/backup_*
exit 0