#!/bin/sh
# IDBOSS store 8091 quick guard: bring store.py back within ~5s
SELF=/data/idboss/store_guard.sh
PIDF=/data/idboss/state/store_guard.pid
LOG=/data/idboss/store_guard.log
PY=/data/idboss/py311/bin/python3
mkdir -p /data/idboss/state 2>/dev/null
if [ -f "$PIDF" ]; then
  old=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$old" ] && kill -0 "$old" 2>/dev/null; then exit 0; fi
fi
echo $$ > "$PIDF"
say(){ echo "[$(date '+%F %T')] $*" >>"$LOG" 2>/dev/null; }
[ -f "$LOG" ] && [ "$(wc -c <"$LOG" 2>/dev/null || echo 0)" -gt 65536 ] && mv -f "$LOG" "$LOG.1"
say "store_guard start pid=$$"
n=0
while :; do
  n=$((n+1))
  if ! netstat -ltn 2>/dev/null | grep -q ':8091 '; then
    say "8091 down, starting store.py"
    ( nohup "$PY" /data/idboss/store.py >>/data/idboss/state/store.log 2>&1 & )
  fi
  sleep 5
done
