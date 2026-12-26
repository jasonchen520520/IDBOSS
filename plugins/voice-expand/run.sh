#!/bin/sh
# IDBOSS 托管入口：旁听原厂语音识别原文，命中歌词口令后调用 hud_daemon 8100 接口。
set -eu
umask 077
: "${PLUGIN_DIR:?PLUGIN_DIR is required}"
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

DATA_DIR="${PLUGIN_DATA_DIR:-$PLUGIN_DIR/data}"
TMP_DIR="${PLUGIN_TMP_DIR:-$DATA_DIR/tmp}"
mkdir -p "$DATA_DIR" "$TMP_DIR"
LOG_FILE="$DATA_DIR/voice-expand.log"

exec "$PLUGIN_DIR/bin/voice-expand" \
  -rules "$PLUGIN_DIR/config/rules.json" \
  -hud "http://127.0.0.1:8100" \
  -registry "http://[::1]:80" \
  -rsi-subscribe "/lge/app_ro/bin/rsi-subscribe" \
  -pidfile "$TMP_DIR/voice-expand.pid" \
  -listen "127.0.0.1:8102" \
  -log "$LOG_FILE"
