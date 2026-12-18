#!/bin/sh
# IDBoss 入口：hudd 服务前台常驻 + 转向灯监听后台
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/hud3}
STATE=/data/idboss/state
mkdir -p "$T" "$STATE" 2>/dev/null || true
LOG=$STATE/hud3.log
PY=python3
command -v "$PY" >/dev/null 2>&1 || PY=python
pkill -f "hudd.py serve 8100" 2>/dev/null || true
pkill -f "trigger_blind.sh auto" 2>/dev/null || true
sleep 0.3
cd "$D" || exit 1
sh "$D/trigger_blind.sh" auto >>"$LOG" 2>&1 &
echo $! > "$STATE/hud3_blind.pid" 2>/dev/null || true
printf 'READY\n' > "$T/ready" 2>/dev/null || true
exec "$PY" "$D/hudd.py" serve 8100 >>"$LOG" 2>&1
