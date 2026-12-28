#!/bin/sh
# 恢复原厂 AR-HUD 与启动链路（不重启整车）
set -e
HUD=/data/local/hud
IMU=/data/lge/ar_creator/imu/imu.txt
SO=/data/lge/ar_creator/imu/libar_probe.so
BACKUP=$HUD/imu.txt.orig
HMIROOT=/vw/hmiroot.sh
HMIROOT_BAK=$HUD/hmiroot.sh.orig
UNIT=/run/systemd/system/arcreator.service.d/override.conf

# 先清屏再停后台；不删帧文件（探针仍映射旧内存，删了会挂住最后一句）。
curl -s --max-time 2 -X POST http://127.0.0.1:8100/off >/dev/null 2>&1 || true
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  cmd=$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null || true)
  case "$cmd" in *bt_watcher.sh*|*carlife_watcher.sh*|*hud_watcher.sh*|*bt_hud_lyric.py*) kill "${p#/proc/}" 2>/dev/null || true ;; esac
done
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null || true; done
for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f /tmp/hud_daemon.pid /tmp/bt_hud_lyric.pid /dev/shm/hud_frame.bin /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock /dev/shm/hud_off /dev/shm/hud_hold

rm -f "$UNIT" /vw/arcreator_override.conf /vw/arcreator_install_override.sh
# 撤掉开机 HUD 钩子（boot-root.sh）并还原阻塞欢迎图
BOOTROOT=/lge/app_rw/wlan/boot-root.sh
if [ -f "$BOOTROOT" ] && grep -q 'IDBOSS-HUD' "$BOOTROOT" 2>/dev/null; then
  awk '/# >>> IDBOSS-HUD >>>/{skip=1} /# <<< IDBOSS-HUD <<</{skip=0;next} !skip{print}' "$BOOTROOT" > "$BOOTROOT.tmp_hud"
  sh -n "$BOOTROOT.tmp_hud" 2>/dev/null && cat "$BOOTROOT.tmp_hud" > "$BOOTROOT" && chmod 755 "$BOOTROOT"
  rm -f "$BOOTROOT.tmp_hud"
fi
WELCOME=/lge/app_ro/ar_creator/data/static_welcome/static_welcome_vw.png
if mountpoint -q "$WELCOME" 2>/dev/null; then umount "$WELCOME" 2>/dev/null || true; fi
rm -f "$HUD/boot_hud.sh" "$HUD/bt_watcher.sh" "$HUD/carlife_watcher.sh" "$HUD/hud_watcher.sh" "$HUD/hud_common.sh" /dev/shm/hud_rect.bin.tmp
if [ -f "$HMIROOT_BAK" ]; then cat "$HMIROOT_BAK" > "$HMIROOT" && chmod 755 "$HMIROOT"; fi
if [ -f "$BACKUP" ]; then
  cat "$BACKUP" > "$IMU"
  chmod 644 "$IMU"
else
  echo "WARN: 没找到 $BACKUP，imu.txt 未改"
fi
rm -f "$SO" /dev/shm/ar_probe.log
systemctl daemon-reload
systemctl reset-failed arcreator.service 2>/dev/null || true
systemctl restart arcreator.service
sleep 2
pid=$(systemctl show -p MainPID --value arcreator.service 2>/dev/null)
echo "RESTORED pid=$pid"
if [ -n "$pid" ] && grep -Fq "libar_probe.so" "/proc/$pid/maps" 2>/dev/null; then
  echo "WARN: 注入仍在，请检查 $HMIROOT"
else
  echo "STOCK_OK"
fi