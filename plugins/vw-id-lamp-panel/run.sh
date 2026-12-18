#!/bin/sh
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/lamp-panel}
STATE=/data/idboss/state
mkdir -p "$T" "$STATE" 2>/dev/null || true
LOG=$STATE/lamp-panel.log
PORT=${LAMP_PANEL_PORT:-8095}
NET=${CAR_NET:-10.173.189.0/24}
iptables -C INPUT -s "$NET" -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || iptables -I INPUT -s "$NET" -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || true
iptables -C INPUT -s "$NET" -p tcp --dport 8443 -j ACCEPT 2>/dev/null || iptables -I INPUT -s "$NET" -p tcp --dport 8443 -j ACCEPT 2>/dev/null || true
[ -f "$D/lamp-panel" ] || { echo "缺 lamp-panel 可执行文件" >>"$LOG"; exit 1; }
[ -f "$D/functions.json" ] || cp "$D/functions.example.json" "$D/functions.json" 2>/dev/null || true
printf 'READY\n' > "$T/ready" 2>/dev/null || true
cd "$D" || exit 1
exec env LAMP_PANEL_PORT="$PORT" ./lamp-panel "$D/functions.json" >>"$LOG" 2>&1
