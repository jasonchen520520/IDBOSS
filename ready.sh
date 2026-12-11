#!/bin/sh
# 上车第一件事：体检。把结果写到 /data/idboss/体检.txt，回传给我
D=/data/idboss
R="$D/体检.txt"
mkdir -p "$D" 2>/dev/null
[ -w "$D" ] || R=/tmp/体检.txt
say(){ echo "$*" >>"$R"; }
: >"$R"
say "==== IDBOSS 上车体检 $(date) ===="
say "uid=$(id -u) host=$(hostname 2>/dev/null) kernel=$(uname -r 2>/dev/null) arch=$(uname -m 2>/dev/null)"
say "版本: $(cat /lge/app_ro/*/version.txt 2>/dev/null | head -1)"
say ""
say "[1] 挂载与空间"
grep ' /data ' /proc/mounts >/dev/null 2>&1 && say "  /data 已挂载" || say "  !! /data 没挂载"
say "  根: $(grep ' / ' /proc/mounts | head -1)"
say "  空间: $(df -k /data 2>/dev/null | tail -1)"
say ""
say "[2] 工具"
for f in /usr/bin/python /usr/bin/python3 /usr/sbin/sshd /usr/bin/socat /usr/sbin/iptables /bin/systemd-run /bin/busybox.suid; do
  [ -x "$f" ] && say "  有 $f" || say "  没有 $f"
done
say "  python版本: $(/usr/bin/python --version 2>&1)"
say "  python3版本: $(/usr/bin/python3 --version 2>&1)"
say ""
say "[3] 现有插件与框架"
say "  /data/plugins: $(ls /data/plugins 2>/dev/null | tr '\n' ' ')"
say "  /data/bench-console: $([ -d /data/bench-console ] && echo 有 || echo 没有)"
say "  /data/idboss: $([ -d /data/idboss ] && echo 已装 || echo 没装)"
say ""
say "[4] HUD 相关（关键）"
say "  ar_creator 目录: $([ -d /lge/app_ro/ar_creator ] && echo 有 || echo 没有)"
say "  arcreator服务: $(systemctl is-active arcreator.service 2>/dev/null)"
say "  weston服务: $(systemctl is-active weston.service 2>/dev/null)"
say "  hud_inject.so: $([ -f /data/local/hud/hud_inject.so ] && echo 在 || echo 不在)"
APID=0
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
  case "$c" in *AR_Creator*) APID=${p#/proc/}; break;; esac
done
say "  AR 进程号: $APID"
if [ "$APID" != "0" ]; then
  grep -q hud_inject "/proc/$APID/maps" 2>/dev/null && say "  >> 注入库已加载，通道可用" || say "  >> 注入库没加载，帧写进去也不会显示"
fi
say "  /dev/shm 可写: $([ -w /dev/shm ] && echo 是 || echo 否)"
say ""
say "[5] 网络"
say "  ip: $(ip -4 addr 2>/dev/null | grep 'inet ' | head -3 | awk '{print $2}' | tr '\n' ' ')"
say "  路由: $(ip route 2>/dev/null | head -1)"
say ""
say "[6] 框架状态"
[ -f "$D/state/status.txt" ] && grep . "$D/state/status.txt" >>"$R" || say "  还没装框架"
say ""
say "==== 完，把这份文件发回去 ===="
sync 2>/dev/null
echo "体检完成：$R"
