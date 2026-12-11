#!/bin/sh
# 五条链路探测：蓝牙 / 手机集成服务 / HUD显示面 / 仪表接口 / 车内网络
O=/data/idboss/调查
mkdir -p "$O" 2>/dev/null || O=/tmp/调查
mkdir -p "$O"
T="$O/链路探测.txt"
: >"$T"
say(){ echo "$*" >>"$T"; }

say "==== 链路探测 $(date) ===="

say ""
say "== 1 蓝牙链路（手机放歌时跑这个）=="
say "bluetoothd: $(pidof bluetoothd 2>/dev/null)"
say "已配对设备:"
for f in /sys/class/bluetooth/*/address; do say "  $(cat "$f" 2>/dev/null)"; done
say "bluez 对象（找 MediaPlayer1）:"
if command -v busctl >/dev/null 2>&1; then
  busctl --system tree org.bluez 2>/dev/null | grep -iE 'player|transport|media' | head -20 | sed 's/^/  /' >>"$T"
  say "当前播放属性:"
  busctl --system get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 2>/dev/null | sed 's/^/  /' >>"$T"
else
  dbus-send --system --print-reply --dest=org.bluez / org.freedesktop.DBus.ObjectManager.GetManagedObjects 2>/dev/null | grep -iE 'player|transport' | head -20 | sed 's/^/  /' >>"$T"
fi
say "抓 6 秒蓝牙属性变化（播放中才有东西）:"
if command -v dbus-monitor >/dev/null 2>&1; then
  timeout 6 dbus-monitor --system "interface='org.bluez.MediaPlayer1'" 2>/dev/null | grep -viE '^$' | head -60 | sed 's/^/  /' >>"$T"
else
  say "  没 dbus-monitor，跳过"
fi

say ""
say "== 2 手机集成服务（歌词到底谁供的）=="
say "监听 49533 的进程:"
netstat -lntp 2>/dev/null | grep 49533 | sed 's/^/  /' >>"$T"
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
  case "$c" in *smartphone*|*Smartphone*|*carplay*|*CarPlay*|*carlife*|*CarLife*)
    say "  PID ${p#/proc/}: $c → $(ls -l "$p/exe" 2>/dev/null | sed 's/.*-> //')";;
  esac
done
say "playbackItems 返回内容（播放中跑）:"
CURL=$(command -v curl 2>/dev/null); [ -n "$CURL" ] || CURL=/usr/bin/curl
"$CURL" -s --max-time 5 'http://[::1]:49533/smartphoneintegration/playbackItems/' 2>/dev/null | head -c 3000 | sed 's/^/  /' >>"$T"
"$CURL" -s --max-time 5 -o /dev/null -w '  http码=%{http_code}\n' 'http://[::1]:49533/smartphoneintegration/playbackItems/' 2>/dev/null >>"$T"

say ""
say "== 3 HUD 显示面（几个屏、哪个是 HUD）=="
say "DRM 卡片:"
ls /sys/class/drm/ 2>/dev/null | sed 's/^/  /' >>"$T"
for c in /sys/class/drm/card*/card*-*; do
  [ -d "$c" ] || continue
  say "  ${c##*/}: status=$(cat "$c/status" 2>/dev/null) enabled=$(cat "$c/enabled" 2>/dev/null)"
  say "     分辨率: $(head -1 "$c/modes" 2>/dev/null)"
done
say "weston 配置:"
for f in /etc/xdg/weston/weston.ini /data/*/weston.ini /lge/app_ro/*/weston.ini; do
  [ -f "$f" ] || continue
  say "  [$f]"; grep -E '^\[|mode|output|transform' "$f" 2>/dev/null | sed 's/^/    /' >>"$T"
done
say "weston 进程: $(pidof weston 2>/dev/null)"
say "arcreator 最近日志:"
journalctl -u arcreator.service -n 30 --no-pager 2>/dev/null | sed 's/^/  /' >>"$T"

say ""
say "== 4 仪表接口（能不能推画面就看这里）=="
say "网卡:"
ip -br a 2>/dev/null | sed 's/^/  /' >>"$T"
say "CAN 设备:"
ls /dev/can* /dev/*can* 2>/dev/null | sed 's/^/  /' >>"$T"
ip -d link 2>/dev/null | grep -iE 'can|vcan' | sed 's/^/  /' >>"$T"
say "SOME-IP / 车载通信进程:"
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
  case "$c" in *someip*|*SOMEIP*|*vsomeip*|*cluster*|*Cluster*|*instrument*|*Instrument*|*canbus*|*can_*)
    say "  PID ${p#/proc/}: $c";;
  esac
done
say "含 someip/can 的库:"
for p in /proc/[0-9]*; do
  [ -r "$p/maps" ] || continue
  grep -ioE '/[^ ]*(someip|vsomeip|canbus|cluster)[^ ]*\.so' "$p/maps" 2>/dev/null | sort -u | head -3 | sed 's/^/  /' >>"$T"
done
say "疑似仪表相关服务单元:"
systemctl list-units --type=service --no-pager 2>/dev/null | grep -iE 'cluster|instrument|ic_|hud|arcreator|display' | sed 's/^/  /' >>"$T"

say ""
say "== 5 车内网络与对端 =="
say "路由:"
ip route 2>/dev/null | sed 's/^/  /' >>"$T"
say "ARP:"
cat /proc/net/arp 2>/dev/null | sed 's/^/  /' >>"$T"

say ""
say "==== 完，把这份发回去 ===="
sync 2>/dev/null
echo "链路探测完成：$T"
