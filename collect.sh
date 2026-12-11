#!/bin/sh
# SSH 通了第一件事：把"车上有什么、怎么启动的"摸清，不拷全量
O=/data/idboss/调查
mkdir -p "$O" 2>/dev/null || O=/tmp/调查
mkdir -p "$O"
T="$O/系统清单.txt"
: >"$T"
say(){ echo "$*" >>"$T"; }

say "==== ICAS3 系统清单 $(date) ===="
say "型号: $(cat /lge/app_ro/*/version.txt 2>/dev/null | head -2)"
say "内核: $(uname -a)"

say ""
say "== A 目录体积（只看，不拷）=="
for d in /lge/app_ro /lge/app_rw /data /vw /home; do
  [ -d "$d" ] || continue
  say "$d : $(du -sk "$d" 2>/dev/null | awk '{print $1}') KB"
done

say ""
say "== B 每个 App 目录里的东西 =="
for d in /lge/app_ro/* /lge/app_rw/*; do
  [ -d "$d" ] || continue
  say "-- $d  ($(du -sk "$d" 2>/dev/null | awk '{print $1}') KB)"
  ls -l "$d" 2>/dev/null | awk 'NR>1{print "   "$5"  "$9}' | head -40
done

say ""
say "== C 所有服务怎么起的（最关键）=="
systemctl list-units --type=service --no-pager 2>/dev/null | awk 'NR>1{print $1" "$4}' >>"$T"
say ""
for u in $(systemctl list-unit-files --type=service --no-pager 2>/dev/null | awk 'NR>1{print $1}'); do
  say "[$u] $(systemctl is-active "$u" 2>/dev/null) / $(systemctl is-enabled "$u" 2>/dev/null)"
  systemctl cat "$u" 2>/dev/null | grep -E 'ExecStart|Environment|User=|WorkingDir' | sed 's/^/   /' >>"$T"
done

say ""
say "== D 端口（手机集成/网络服务在哪）=="
netstat -lntp 2>/dev/null | sed 's/^/  /' >>"$T" || ss -lntp 2>/dev/null | sed 's/^/  /' >>"$T"

say ""
say "== E 正在跑的进程 + 它们加载的库 =="
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
  [ -z "$c" ] && continue
  say "  ${p#/proc/} : $c"
  grep -o '/[^ ]*\.so' "$p/maps" 2>/dev/null | sort -u | grep -v '^/usr/lib' | sed 's/^/      lib /' >>"$T"
done

say ""
say "== F 关键可执行文件指纹 =="
for f in /lge/app_ro/*/bin/* /lge/app_rw/*/*.sh /usr/bin/*hmi* ; do
  [ -f "$f" ] || continue
  say "  $(ls -l "$f" | awk '{print $5}')  $(md5sum "$f" | awk '{print $1}')  $f"
done

say ""
say "== G 安卓/Java 侧 =="
ls -l /data/plugins 2>/dev/null | sed 's/^/  /' >>"$T"
find /data /lge -name '*.jar' -maxdepth 6 2>/dev/null | head -30 | sed 's/^/  jar /' >>"$T"

say ""
say "==== 完 ===="
tar -czf "$O/清单.tar.gz" -C "$(dirname "$T")" "$(basename "$T")" 2>/dev/null
sync 2>/dev/null
echo "调查完成：$T"
echo "打包：$O/清单.tar.gz  ($(du -k "$O/清单.tar.gz" 2>/dev/null | awk '{print $1}') KB)"
