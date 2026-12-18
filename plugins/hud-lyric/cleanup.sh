#!/bin/sh
pkill -f "hud_lyric.py serve 8099" 2>/dev/null || true
rm -f "${PLUGIN_TMP_DIR:-/tmp/hud-lyric}/ready" 2>/dev/null || true
