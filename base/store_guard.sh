#!/bin/sh
# IDBOSS 8091 商店守护：端口不在就 5 秒内拉回；只允许一个守护、只允许一个 store.py。
# 端口检测直接读 /proc/net/tcp（8091=0x1F9B），不依赖 netstat。
SELF=/data/idboss/store_guard.sh
PIDF=/data/idboss/state/store_guard.pid
LOG=/data/idboss/store_guard.log
PY=/data/idboss/py311/bin/python3
mkdir -p /data/idboss/state 2>/dev/null
# 单实例锁：watchdog 与手动启动并发时，只有一个能进来
exec 9>/data/idboss/state/store_guard.lock
flock -n 9 || exit 0
if [ -f "$PIDF" ]; then
  old=$(cat "$PIDF" 2>/dev/null)
  [ -n "$old" ] && kill -0 "$old" 2>/dev/null && exit 0
fi
echo $$ > "$PIDF"
say(){ echo "[$(date '+%F %T')] $*" >>"$LOG" 2>/dev/null; }
[ -f "$LOG" ] && [ "$(wc -c <"$LOG" 2>/dev/null || echo 0)" -gt 65536 ] && mv -f "$LOG" "$LOG.1"
say "store_guard start pid=$$"

listening(){
  for f in /proc/net/tcp /proc/net/tcp6; do
    [ -r "$f" ] || continue
    awk 'NR>1 && $4=="0A"{ n=split($2,a,":"); if (a[n]=="1F9B") { print "y"; exit } }' "$f" 2>/dev/null | grep -q y && return 0
  done
  return 1
}

store_pids(){
  for d in /proc/[0-9]*; do
    [ -r "$d/cmdline" ] || continue
    c=$(tr '\0' ' ' <"$d/cmdline" 2>/dev/null)
    case "$c" in
      "$PY /data/idboss/store.py "*|"$PY /data/idboss/store.py") echo "${d#/proc/}" ;;
    esac
  done
}

while :; do
  pids=$(store_pids)
  if listening; then
    cnt=$(echo "$pids" | grep -c .)
    if [ "$cnt" -gt 1 ]; then
      keep=$(echo "$pids" | head -1)
      for p in $pids; do
        [ "$p" = "$keep" ] && continue
        kill "$p" 2>/dev/null && say "8091 已在，清掉多余 store.py pid=$p"
      done
    fi
  else
    if [ -n "$pids" ]; then
      for p in $pids; do kill "$p" 2>/dev/null; done
      say "8091 down 且有残留 store.py（$pids），清理后重拉"
      sleep 1
    fi
    say "8091 down, starting store.py"
    ( nohup "$PY" /data/idboss/store.py >>/data/idboss/state/store.log 2>&1 & )
  fi
  sleep 5
done
