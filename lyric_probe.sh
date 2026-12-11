#!/bin/sh
# 歌词从哪来：手机蓝牙放歌时跑这个（必须在放歌状态）
O=/data/idboss/调查
mkdir -p "$O" 2>/dev/null || O=/tmp/调查
mkdir -p "$O"
T="$O/歌词探测.txt"
: >"$T"
say(){ echo "$*" >>"$T"; }

say "==== 歌词探测 $(date) ===="

say ""
say "== 1 蓝牙到底给了什么（抓 8 秒，播放中才有变化）=="
if command -v dbus-monitor >/dev/null 2>&1; then
  timeout 8 dbus-monitor --system "interface='org.bluez.MediaPlayer1'" 2>/dev/null | head -80 | sed 's/^/  /' >>"$T"
else
  say "  没有 dbus-monitor"
fi
if command -v busctl >/dev/null 2>&1; then
  say "  MediaPlayer1 当前属性:"
  for o in $(busctl --system tree org.bluez 2>/dev/null | grep -i player | awk '{print $1}'); do
    busctl --system introspect org.bluez "$o" org.bluez.MediaPlayer1 2>/dev/null | sed 's/^/    /' >>"$T"
  done
fi

say ""
say "== 2 车机里谁在弄歌词（进程）=="
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
  case "$c" in *lyric*|*Lyric*|*lrc*|*LRC*|*music*|*Music*|*media*|*Media*|*player*|*Player*)
    say "  PID ${p#/proc/}: $c";;
  esac
done

say ""
say "== 3 车机里的歌词文件（缓存）=="
for d in /data /lge/app_rw /vw; do
  [ -d "$d" ] || continue
  find "$d" -maxdepth 5 \( -iname '*.lrc' -o -iname '*.krc' -o -iname '*lyric*' \) 2>/dev/null | head -20 | sed 's/^/  /' >>"$T"
done

say ""
say "== 4 名字里带 lyric 的程序和库 =="
for d in /lge/app_ro /lge/app_rw /vw; do
  [ -d "$d" ] || continue
  find "$d" -maxdepth 3 -iname '*lyric*' 2>/dev/null | head -15 | sed 's/^/  /' >>"$T"
done

say ""
say "== 5 所有本地监听端口（手机集成/媒体服务都在这）=="
netstat -lntp 2>/dev/null | sed 's/^/  /' >>"$T"

say ""
say "== 6 49533 当前返回（播放中跑）=="
CURL=$(command -v curl 2>/dev/null); [ -n "$CURL" ] || CURL=/usr/bin/curl
"$CURL" -s --max-time 5 'http://[::1]:49533/smartphoneintegration/playbackItems/' 2>/dev/null | head -c 4000 | sed 's/^/  /' >>"$T"

say ""
say "== 7 内存里有没有歌词字样（抓得到说明是文本）=="
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
  case "$c" in *music*|*Music*|*media*|*Media*|*hmi*|*HMI*|*MIB*) say "  候选进程 ${p#/proc/}: $c";; esac
done

say ""
say "==== 完，放歌状态下跑，把这份发回 ===="
sync 2>/dev/null
echo "歌词探测完成：$T"
