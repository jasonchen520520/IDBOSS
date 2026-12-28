#!/bin/sh
# 等 weston 和 MIBMain 就绪后再启动 AR；失败自动回落原厂 ar_run.sh，避免早启死循环。
i=0
while [ $i -lt 120 ]; do
  if [ -S /run/platform/weston/wayland-0 ] && ps -eo args | grep -q '[d]e.vw.mib.MIBMain'; then
    break
  fi
  sleep 1
  i=$((i+1))
done
sleep 10
if grep -q 'libar_probe.so' /data/lge/ar_creator/imu/imu.txt 2>/dev/null; then
  exec /data/lge/ar_creator/imu/imu.txt
fi
exec /lge/app_ro/ar_creator/ar_run.sh