#!/bin/sh
# screen_off.sh —— 一键息屏 / 亮屏
# 出处：抖音「kingman」的老款 ID4 一键息屏插件，思路照抄，实现自己写，未实测。
# 用法：sh /data/idboss/screen_off.sh off
#       sh /data/idboss/screen_off.sh on
#       sh /data/idboss/screen_off.sh status
#
# 说明：车机中控屏画面是 5F 分区（QNX）画的，Android 层未必能直接灭屏，
#       所以三路都试：背光节点、Android 电源键、亮度设置。
#       哪条通，明天上车一看日志就知道。
# 风险：熄屏后如果按键叫不回来，锁车再上车（断电重上电）会恢复，不用拆车。

set -u
STATE=/data/idboss/data/screen-off
LOG=/data/idboss/logs/screen-off.log
ORIG=$STATE/orig.txt
mkdir -p "$STATE" 2>/dev/null || true
: >>"$LOG" 2>/dev/null || true

say() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG" 2>/dev/null || true; echo "$*"; }

find_bl() {
  for f in /sys/class/backlight/*/brightness /sys/class/leds/lcd-backlight/brightness; do
    [ -f "$f" ] && { echo "$f"; return 0; }
  done
  for f in /sys/class/leds/*brightness; do
    case "$f" in *lcd*|*backlight*|*panel*) [ -f "$f" ] && { echo "$f"; return 0; } ;; esac
  done
  echo ""
}

do_off() {
  BL=`find_bl`
  if [ -n "$BL" ]; then
    if [ ! -f "$ORIG" ]; then cat "$BL" >"$ORIG" 2>/dev/null; fi
    echo 0 >"$BL" 2>/dev/null && say "背光写 0 成功：$BL" || say "背光写失败：$BL"
  else
    say "没找到可写的背光节点"
  fi
  # Android 层电源键（有的车机这条直接黑屏）
  input keyevent 26 >/dev/null 2>&1 && say "已发 Android 电源键 keyevent 26"
  # 有的车机用 svc 关屏
  svc power stayon false >/dev/null 2>&1 || true
  say "off 执行完"
}

do_on() {
  BL=`find_bl`
  if [ -n "$BL" ] && [ -f "$ORIG" ]; then
    V=`cat "$ORIG" 2>/dev/null`
    if [ -n "$V" ]; then echo "$V" >"$BL" 2>/dev/null && say "背光恢复为 $V：$BL"; fi
  fi
  input keyevent 26 >/dev/null 2>&1 && say "已发 Android 电源键唤醒"
  say "on 执行完（若还黑，锁车再上车）"
}

do_status() {
  BL=`find_bl`
  say "背光节点：${BL:-没找到}"
  [ -n "$BL" ] && say "当前值：`cat "$BL" 2>/dev/null`"
  [ -f "$ORIG" ] && say "记下的原值：`cat "$ORIG" 2>/dev/null`" || say "还没有记原值（还没熄过屏）"
}

case "${1:-status}" in
  off) do_off ;;
  on)  do_on ;;
  status) do_status ;;
  *) say "用法：screen_off.sh off | on | status" ;;
esac
