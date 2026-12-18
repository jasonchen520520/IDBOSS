#!/bin/sh
pkill -f "lyric_core.py --src cp" 2>/dev/null || true
rm -f "${PLUGIN_TMP_DIR:-/tmp/hud-lyric-cp}/ready" 2>/dev/null || true
