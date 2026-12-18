#!/bin/sh
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/borderfix}
STATE=/data/idboss/state
mkdir -p "$T" "$STATE" 2>/dev/null || true
LOG=$STATE/borderfix.log
[ -x /lge/hmi/jvm/bin/java ] || { echo "缺少 /lge/hmi/jvm/bin/java，插件不启动" >>"$LOG"; exit 1; }
printf 'READY\n' > "$T/ready" 2>/dev/null || true
last=""
while :; do
  pid=$(ps -eo pid,args 2>/dev/null | grep 'de.vw.mib.installation' | grep -v grep | awk '{print $1}' | head -1)
  if [ -n "$pid" ] && [ "$pid" != "$last" ]; then
    rm -f /tmp/borderfix.done
    last=$pid
    sh "$D/boot.sh" >>"$LOG" 2>&1 &
  fi
  sleep 5
done
