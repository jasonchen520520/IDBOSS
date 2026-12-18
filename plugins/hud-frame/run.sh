#!/bin/sh
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/hud-frame}
STATE=/data/idboss/state
mkdir -p "$T" "$STATE" 2>/dev/null || true
LOG=$STATE/hud-frame.log
PY=python3
command -v "$PY" >/dev/null 2>&1 || PY=python
command -v "$PY" >/dev/null 2>&1 || PY=/usr/bin/python
pkill -f "hud_car.py run" 2>/dev/null || true
sleep 0.3
printf 'READY\n' > "$T/ready" 2>/dev/null || true
exec "$PY" "$D/hud_car.py" run >>"$LOG" 2>&1
