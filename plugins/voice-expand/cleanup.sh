#!/bin/sh
# 停掉本插件进程；不碰 speech-cn / sds-cn / vw-hmi，不重启车机，不改原厂文件。
P=/data/idboss/plugins/voice-expand/bin/voice-expand
for d in /proc/[0-9]*; do
  [ "$d" = "/proc/$$" ] && continue
  [ -r "$d/cmdline" ] || continue
  c=$(tr '\0' ' ' < "$d/cmdline" 2>/dev/null)
  case "$c" in
    *"$P"*) kill "${d#/proc/}" 2>/dev/null ;;
  esac
done
sleep 1
for d in /proc/[0-9]*; do
  [ "$d" = "/proc/$$" ] && continue
  [ -r "$d/cmdline" ] || continue
  c=$(tr '\0' ' ' < "$d/cmdline" 2>/dev/null)
  case "$c" in
    *"$P"*) kill -9 "${d#/proc/}" 2>/dev/null ;;
  esac
done
echo "OK: IDBOSS 语音扩展包已停止（原厂语音未动）"
