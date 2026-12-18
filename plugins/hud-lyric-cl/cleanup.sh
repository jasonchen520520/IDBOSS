#!/bin/sh
pkill -f "lyric_core.py --src all" 2>/dev/null || true
rm -f "${PLUGIN_TMP_DIR:-/tmp/hud-lyric-cl}/ready" 2>/dev/null || true
