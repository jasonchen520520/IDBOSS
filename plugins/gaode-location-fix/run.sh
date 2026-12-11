#!/bin/sh
# run.sh —— 高德联网与定位修复（守护型后台插件）
# 只诊断、不擅自动手；apply=true 时才做低风险修复（校时 / 放开 GPS 节点权限 / 补 DNS）
set -u
umask 077
: "${PLUGIN_DIR:?PLUGIN_DIR is required}"
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

ME=$PLUGIN_DIR
TMP=${PLUGIN_TMP_DIR:-/tmp/gaode-location-fix}
STATE=${PLUGIN_STATE_DIR:-/data/idboss/state}
mkdir -p "$TMP" "$STATE" 2>/dev/null || true
LOG="$STATE/gaode-location-fix.log"

CFG="$ME/config.default.json"
if [ -f /data/idboss/config/gaode-location-fix.json ]; then
  CFG=/data/idboss/config/gaode-location-fix.json
fi
# 框架通过 PLUGIN_CONFIG 下发的配置优先
if [ -n "${PLUGIN_CONFIG:-}" ] && [ -f "${PLUGIN_CONFIG}" ]; then
  CFG=$PLUGIN_CONFIG
fi

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$*" >> "$LOG" 2>/dev/null || true
}

cfg_get() {
  _v=$(grep -o "\"$1\"[[:space:]]*:[[:space:]]*[^,}]*" "$CFG" 2>/dev/null | head -1 \
       | sed 's/.*:[[:space:]]*//' | tr -d '"' | tr -d ' ')
  if [ -n "$_v" ]; then printf '%s\n' "$_v"; else printf '%s\n' "$2"; fi
}

apply=$(cfg_get apply false)
fixdns=$(cfg_get fix_dns false)
interval=$(cfg_get interval 30)
case "$interval" in ''|*[!0-9]*) interval=30 ;; esac
[ "$interval" -ge 5 ] || interval=30

. "$ME/diagnose.sh"

log "启动 v0.1.0 apply=$apply fix_dns=$fixdns interval=${interval}s"

# 守护型后台插件：进程起来即就绪，诊断在后台跑，结果进日志和 state 报告
printf 'READY\n' > "$TMP/ready"

trap 'rm -f "$TMP/ready"; exit 0' INT TERM
trap 'rm -f "$TMP/ready"' EXIT

n=0
while :; do
  n=$((n + 1))
  code=$(diag_run "$apply" "$fixdns" 2>/dev/null | tail -1)
  [ -n "$code" ] || code=ERR
  log "第 ${n} 轮: $code"
  sleep "$interval"
done
