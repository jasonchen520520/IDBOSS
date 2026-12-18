#!/bin/sh
pkill -f "hud_car.py run" 2>/dev/null || true
rm -f "${PLUGIN_TMP_DIR:-/tmp/hud-frame}/ready" 2>/dev/null || true
