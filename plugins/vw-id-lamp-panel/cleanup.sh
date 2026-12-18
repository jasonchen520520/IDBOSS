#!/bin/sh
pkill -f "lamp-panel .*functions.json" 2>/dev/null || true
rm -f "${PLUGIN_TMP_DIR:-/tmp/lamp-panel}/ready" 2>/dev/null || true
