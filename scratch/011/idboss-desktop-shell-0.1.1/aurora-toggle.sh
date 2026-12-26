#!/bin/sh
# 切回原厂 / 再显示 IDBOOS
case "$1" in
  hide|0|off) echo 0 > /dev/shm/idboss_aurora_show; echo "hidden -> OEM" ;;
  show|1|on)  echo 1 > /dev/shm/idboss_aurora_show; echo "shown -> IDBOOS" ;;
  *) echo "usage: $0 show|hide"; exit 1 ;;
esac
