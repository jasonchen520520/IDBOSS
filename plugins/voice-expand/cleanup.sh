#!/bin/sh
# 停掉本插件守护；只按 pidfile 精确停，不碰其他服务。
set -eu
umask 077
: "${PLUGIN_DIR:?PLUGIN_DIR is required}"
DATA_DIR="${PLUGIN_DATA_DIR:-$PLUGIN_DIR/data}"
TMP_DIR="${PLUGIN_TMP_DIR:-$DATA_DIR/tmp}"
PID_FILE="$TMP_DIR/voice-expand.pid"
if [ -f "$PID_FILE" ]; then
  PID=$(cat "$PID_FILE" 2>/dev/null || true)
  if [ -n "${PID:-}" ] && [ -r "/proc/$PID/cmdline" ] && tr '\0' ' ' <"/proc/$PID/cmdline" | grep -q 'voice-expand'; then
    kill "$PID" 2>/dev/null || true
    i=0
    while [ "$i" -lt 20 ] && kill -0 "$PID" 2>/dev/null; do
      sleep 0.2
      i=$((i + 1))
    done
    if kill -0 "$PID" 2>/dev/null; then
      kill -9 "$PID" 2>/dev/null || true
    fi
  fi
  rm -f "$PID_FILE"
fi
exit 0
