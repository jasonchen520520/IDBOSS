#!/bin/sh
# cleanup.sh —— 停止插件时还原所有改动，保证卸载后车机跟没装过一样
set -u
umask 077
: "${PLUGIN_DIR:?PLUGIN_DIR is required}"
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

TMP=${PLUGIN_TMP_DIR:-/tmp/gaode-location-fix}
STATE=${PLUGIN_STATE_DIR:-/data/idboss/state}
LOG="$STATE/gaode-location-fix.log"

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$*" >> "$LOG" 2>/dev/null || true
}

rc=0

# 还原 GPS 节点权限
if [ -f "$TMP/perm.bak" ]; then
  while read -r n mode; do
    [ -n "$n" ] || continue
    [ -e "$n" ] || continue
    if chmod "$mode" "$n" 2>/dev/null; then
      log "还原权限 $n -> $mode"
    else
      log "还原权限失败 $n -> $mode"
      rc=1
    fi
  done < "$TMP/perm.bak"
  rm -f "$TMP/perm.bak"
fi

# 还原 DNS 配置
if [ -f "$TMP/dns.bak" ]; then
  for p in /etc/resolv.conf /data/resolv.conf /run/resolv.conf; do
    [ -f "$p" ] || continue
    if cp "$TMP/dns.bak" "$p" 2>/dev/null; then
      log "还原 DNS 配置 $p"
    else
      log "还原 DNS 配置失败 $p"
      rc=1
    fi
  done
  rm -f "$TMP/dns.bak"
fi

rm -f "$TMP/ready" "$TMP/report.txt"

if [ "$rc" -eq 0 ]; then
  printf 'CLEAN\n' > "$TMP/cleanup.status"
  log "已清理，无残留"
else
  printf 'FAILED: 有改动未能还原\n' > "$TMP/cleanup.status"
  log "清理未完全成功，见上"
fi
exit "$rc"
