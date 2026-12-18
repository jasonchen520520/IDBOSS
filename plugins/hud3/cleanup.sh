#!/bin/sh
pkill -f "hudd.py serve 8100" 2>/dev/null || true
pkill -f "trigger_blind.sh auto" 2>/dev/null || true
rm -f "${PLUGIN_TMP_DIR:-/tmp/hud3}/ready" 2>/dev/null || true
