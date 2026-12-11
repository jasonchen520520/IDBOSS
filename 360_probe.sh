#!/bin/sh
# 360 影像触发链路探测：画面是谁画的、信号从哪来、能不能被外部拉起
O=/data/idboss/调查
mkdir -p "$O" 2>/dev/null || O=/tmp/调查
mkdir -p "$O"
T="$O/360探测.txt"
: >"$T"
say(){ echo "$*" >>"$T"; }

say "==== 360 探测 $(date) ===="

say ""
say "== 1 360 / 全景相关进程 =="
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
  case "$c" in *pano*|*Pano*|*avm*|*AVM*|*360*|*park*|*Park*|*camera*|*Camera*|*rvc*|*RVC*)
    say "  PID ${p#/proc/}: $c";;
  esac
done

say ""
say "== 2 360 相关服务 =="
systemctl list-units --type=service --no-pager 2>/dev/null | grep -iE 'pano|avm|360|park|cam|rvc|video|display' | sed 's/^/  /' >>"$T"

say ""
say "== 3 360 相关程序与库 =="
for d in /lge/app_ro /lge/app_rw /vw /usr/lib; do
  [ -d "$d" ] || continue
  find "$d" -maxdepth 3 \( -iname '*pano*' -o -iname '*avm*' -o -iname '*park*' -o -iname '*rvc*' -o -iname '*camera*' \) 2>/dev/null | head -20 | sed 's/^/  /' >>"$T"
done

say ""
say "== 4 CAN / 车辆总线（方向盘角度、转向灯从哪来）=="
say "  CAN 设备: $(ls /dev/can* /dev/*can* 2>/dev/null | tr '\n' ' ')"
ip -d link 2>/dev/null | grep -iE 'can|vcan' | sed 's/^/  /' >>"$T"
say "  socketcan 是否可读: $([ -r /dev/can0 ] && echo 可读 || echo 不可读或无设备)"
say "  载有车辆信号库的进程:"
for p in /proc/[0-9]*; do
  [ -r "$p/maps" ] || continue
  m=$(grep -ioE '/[^ ]*(can|vehicle|carinfo|sas|someip)[^ ]*\.so' "$p/maps" 2>/dev/null | sort -u | head -2)
  [ -n "$m" ] && say "    ${p#/proc/}: $m"
done

say ""
say "== 5 安卓侧有没有（能 adb 说明有安卓域）=="
say "  adb: $(command -v adb 2>/dev/null || echo 无)"
say "  /system 目录: $([ -d /system ] && echo 有 || echo 没有)"
say "  pm 命令: $(command -v pm 2>/dev/null || echo 无)"

say ""
say "== 6 显示面（倒车画面落在哪个屏）=="
for c in /sys/class/drm/card*/card*-*; do
  [ -d "$c" ] || continue
  say "  ${c##*/}: status=$(cat "$c/status" 2>/dev/null) $(head -1 "$c/modes" 2>/dev/null)"
done

say ""
say "== 7 当前前台/顶层窗口（挂 R 挡时跑一次做对比）=="
if [ -f /data/idboss/state/status.txt ]; then
  say "  框架状态:"; sed 's/^/    /' /data/idboss/state/status.txt >>"$T"
fi
say ""
say "==== 完 ===="
sync 2>/dev/null
echo "360 探测完成：$T"
