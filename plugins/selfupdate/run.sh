#!/bin/sh
# IDBOSS ID4 底座更新：把商店页面与 store.py 换成本地可更新版
# 只做一次；本机版本比负载新时自动跳过，不会把新界面覆盖成旧版。
D=${IDBOSS_DIR:-/data/idboss}
HERE=$(cd "$(dirname "$0")" && pwd)
LOG=$D/state/selfupdate.log
mkdir -p "$D/state" "$D/web" 2>/dev/null
say(){ echo "[$(date '+%F %T')] $*" >>"$LOG" 2>/dev/null; }

pver=$(sed -n 's/.*name="idboss-ui" content="\([^"]*\)".*/\1/p' "$HERE/payload/index.html" 2>/dev/null | head -1)
lver=$(sed -n 's/.*name="idboss-ui" content="\([^"]*\)".*/\1/p' "$D/web/index.html" 2>/dev/null | head -1)
say "payload=$pver local=$lver"

if [ -n "$lver" ] && [ -n "$pver" ] && [ ! "$lver" \< "$pver" ]; then
  say "本机已是 $lver（负载 $pver），跳过"
  echo done > "$D/state/selfupdate.done"
  exit 0
fi

ts=$(date +%Y%m%d-%H%M%S)
[ -f "$D/web/index.html" ] && cp -f "$D/web/index.html" "$D/web/index.html.bak-$ts" && say "备份旧界面"
cp -f "$HERE/payload/index.html" "$D/web/index.html" && say "换新界面 $(wc -c <"$D/web/index.html") 字节"
[ -f "$D/store.py" ] && cp -f "$D/store.py" "$D/store.py.bak-$ts" && say "备份旧 store.py"
cp -f "$HERE/payload/store.py" "$D/store.py" && say "换新 store.py $(wc -c <"$D/store.py") 字节"
if [ -f "$HERE/payload/market.py" ]; then
  [ -f "$D/market.py" ] && cp -f "$D/market.py" "$D/market.py.bak-$ts" && say "备份旧 market.py"
  cp -f "$HERE/payload/market.py" "$D/market.py" && say "换新 market.py（带镜像换道）"
  chmod 644 "$D/market.py" 2>/dev/null
fi
if [ -f "$HERE/payload/index_snapshot.json" ]; then
  cp -f "$HERE/payload/index_snapshot.json" "$D/index_snapshot.json" && say "放内置目录快照 $(wc -c <"$D/index_snapshot.json") 字节"
fi
chmod 644 "$D/web/index.html" "$D/store.py" 2>/dev/null

# 让商店进程换成新代码：杀掉，加载器 30 秒内自动拉起
pidf=$D/state/store.pid
if [ -f "$pidf" ]; then
  p=$(cat "$pidf" 2>/dev/null)
  if [ -n "$p" ] && [ -d "/proc/$p" ]; then
    say "重启商店进程 $p"
    kill "$p" 2>/dev/null
  fi
else
  for pr in /proc/[0-9]*; do
    [ -r "$pr/cmdline" ] || continue
    c=$(tr '\000' ' ' <"$pr/cmdline" 2>/dev/null)
    case "$c" in *python*store.py*) say "重启商店进程 ${pr#/proc/}"; kill "${pr#/proc/}" 2>/dev/null;; esac
  done
fi
# 等 2 秒：加载器没来得及拉起就自己补一条
sleep 2
alive=0
for pr in /proc/[0-9]*; do
  [ -r "$pr/cmdline" ] || continue
  c=$(tr '\000' ' ' <"$pr/cmdline" 2>/dev/null)
  case "$c" in *python*store.py*) alive=1;; esac
done
if [ "$alive" = "0" ]; then
  say "加载器没拉起，自己启动商店"
  PYB="$D/py311/bin/python3"; [ -x "$PYB" ] || PYB=/usr/bin/python
  ( nohup "$PYB" "$D/store.py" >>"$D/state/store.log" 2>&1 & )
  sleep 1
fi
echo done > "$D/state/selfupdate.done"
say "完成，刷新商店页面即可看到更新中心"
exit 0
