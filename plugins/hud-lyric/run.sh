#!/bin/sh
set -eu
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/hud-lyric}
STATE=/data/idboss/state
mkdir -p "$T" "$STATE" 2>/dev/null || true
LOG=$STATE/hud-lyric.log
PY=python3
command -v "$PY" >/dev/null 2>&1 || PY=python
[ -f "$D/hud_lyric.py" ] || { echo "缺 hud_lyric.py" >>"$LOG"; exit 1; }
pkill -f "hud_lyric.py serve 8099" 2>/dev/null || true
sleep 0.3
printf 'READY\n' > "$T/ready" 2>/dev/null || true
exec "$PY" "$D/hud_lyric.py" serve 8099 >>"$LOG" 2>&1
