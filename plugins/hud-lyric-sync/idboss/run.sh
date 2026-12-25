#!/bin/sh
# IDBOSS 托管入口：确保 HUD 歌词看守 v5 在跑
W=/data/local/hud/hud_watcher.sh
LOG=/data/local/hud/hud_watcher.log
[ -f "$W" ] || { echo "$(date '+%F %T') idboss: missing $W" >>"$LOG"; exit 0; }
if ! pgrep -f "$W" >/dev/null 2>&1; then
  nohup /bin/sh "$W" >>"$LOG" 2>&1 </dev/null &
  echo "$(date '+%F %T') idboss: hud_watcher started" >>"$LOG"
fi
exit 0
