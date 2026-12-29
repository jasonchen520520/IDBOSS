#!/bin/sh
# IDBOSS ID4 CarLife 全屏 V14 (3001 / HCN1.1.153 / 1560x700)
# 只做运行时布局：watch.sh 守住 displaymanagement 的 CarLife 画布，
# 通过 attach loader 把 SnapLayoutAgentV14f 挂进 HMI JVM 里改布局，不改原厂 JAR。
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/carlife-fullscreen-v14}
mkdir -p "$T" 2>/dev/null || true
export AGENT="$D/snap-layout-v3.5f.jar"
export CMD="$D/layout14.cmd"
export STATUS="$D/layout14.status"
export LOCK="$D/layout14.lock"
export SNAP="$D/factory.state"
export PORT=47671
export POLL=0.10
export JAVA=${JAVA:-/lge/hmi/jvm/bin/java}
export TOOLS=${TOOLS:-/lge/hmi/jvm/lib/tools.jar}
pkill -f "$D/watch.sh" 2>/dev/null || true
rm -f "$D/watch.pid"
printf 'READY\n' > "$T/ready" 2>/dev/null || true
exec sh "$D/watch.sh"
