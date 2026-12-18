#!/bin/sh
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/hud-lyric-bt}
STATE=/data/idboss/state
mkdir -p "$T" "$STATE" 2>/dev/null || true
LOG=$STATE/hud-lyric-bt.log
PY=python3
command -v "$PY" >/dev/null 2>&1 || PY=python
pkill -f "lyric_core.py --src bt" 2>/dev/null || true
sleep 0.3
printf 'READY\n' > "$T/ready" 2>/dev/null || true
cd "$D" || exit 1
exec "$PY" lyric_core.py --src bt >>"$LOG" 2>&1
