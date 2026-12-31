#!/bin/sh
# IDBOSS HUD 看守守护 v3：5 秒探活 hud_watcher.sh（直接扫 /proc，不依赖 ps）
# 单实例用 pidfile + cmdline 校验（不用 flock：锁 fd 会被拉起的子进程继承，守护重启后拿不到锁）
D=/data/local/hud
LOG=$D/hud_guard.log
PIDF=/data/idboss/state/hud_guard.pid
mkdir -p /data/idboss/state 2>/dev/null
[ -f "$LOG" ] && [ "$(wc -c <"$LOG" 2>/dev/null || echo 0)" -gt 131072 ] && mv -f "$LOG" "$LOG.1"
if [ -f "$PIDF" ]; then
  old=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$old" ] && [ -r "/proc/$old/cmdline" ]; then
    c=$(tr '\0' ' ' <"/proc/$old/cmdline" 2>/dev/null)
    case "$c" in "/bin/sh /data/idboss/hud_guard.sh "*) exit 0;; esac
  fi
fi
echo $$ > "$PIDF"
log(){ echo "$(date '+%F %T') $*" >>"$LOG" 2>/dev/null; }
wpid(){
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    c=$(tr '\0' ' ' <"$p/cmdline" 2>/dev/null)
    case "$c" in "/bin/sh $D/hud_watcher.sh "*) echo "${p#/proc/}";; esac
  done
}
log "hud_guard v3 start (pid $$)"
n=0
while true; do
  ps_list=$(wpid)
  cnt=$(printf "%s" "$ps_list" | grep -c . )
  if [ "$cnt" -eq 0 ]; then
    if [ -f "$D/hud_watcher.sh" ]; then
      nohup /bin/sh "$D/hud_watcher.sh" >>"$D/hud_watcher.log" 2>&1 </dev/null 9>&- &
      n=$((n+1))
      log "watcher 不在，已拉起 #$n"
    else
      log "watcher 脚本缺失，无法拉起"
    fi
  elif [ "$cnt" -gt 1 ]; then
    keep=$(printf "%s\n" "$ps_list" | sort -n | head -n 1)
    for x in $ps_list; do
      [ "$x" = "$keep" ] || { kill "$x" 2>/dev/null; log "重复 watcher $x 已清理（保留 $keep）"; }
    done
  fi
  sleep 5
done
