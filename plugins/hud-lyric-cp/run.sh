#!/bin/sh
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/hud-lyric-cp}
STATE=/data/idboss/state
mkdir -p "$T" "$STATE" 2>/dev/null || true
LOG=$STATE/hud-lyric-cp.log
PY=python3
command -v "$PY" >/dev/null 2>&1 || PY=python
pkill -f "lyric_core.py --src cp" 2>/dev/null || true
sleep 0.3
printf 'READY\n' > "$T/ready" 2>/dev/null || true
cd "$D" || exit 1
exec "$PY" lyric_core.py --src cp >>"$LOG" 2>&1
