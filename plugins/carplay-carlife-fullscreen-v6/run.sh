#!/bin/sh
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/carplay-fs}
mkdir -p "$T" 2>/dev/null || true
export AGENT="$D/snap-layout-v2.2.jar"
export JAVA=${JAVA:-/lge/hmi/jvm/bin/java}
export TOOLS=${TOOLS:-/lge/hmi/jvm/lib/tools.jar}
pkill -f "/watch.sh" 2>/dev/null || true
rm -f "$D/watch.pid"
printf 'READY\n' > "$T/ready" 2>/dev/null || true
exec sh "$D/watch.sh"
