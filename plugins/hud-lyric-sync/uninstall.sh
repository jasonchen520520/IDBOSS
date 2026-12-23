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

for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null || true; done
rm -f /tmp/hud_daemon.pid /dev/shm/hud_rect.bin /dev/shm/hud_frame.bin /dev/shm/hud_light_cap.png /dev/shm/hud_light_cap.png.tmp /dev/shm/hud_light_cap.png.lock /dev/shm/hud_off

rm -f "$UNIT" /vw/arcreator_override.conf /vw/arcreator_install_override.sh
[ -f "$HMIROOT_BAK" ] && cat "$HMIROOT_BAK" > "$HMIROOT" && chmod 755 "$HMIROOT"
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