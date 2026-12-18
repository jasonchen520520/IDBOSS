#!/bin/sh
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
pkill -f "$D/watch.sh" 2>/dev/null || true
rm -f "$D/watch.pid" "${PLUGIN_TMP_DIR:-/tmp/carplay-fs}/ready" 2>/dev/null || true
