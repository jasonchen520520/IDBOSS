#!/bin/sh
# HUD 歌词/红绿灯投放看守 v4（2026-12-25）
# 只做三件事：
#   1) 手机 CarLife 会话连上时，按需拉起我方 hud_daemon / light_capture 并开启投放；
#   2) 会话断开时，先发全透明空帧清屏，再停掉我方后台并清 HUD 临时缓存；
#   3) 没连 CarLife/没放歌的空闲时间只做只读探测，绝不拉起任何东西，绝不动原厂服务。
# 红线：只允许启停我方自己的 hud_daemon / light_capture；不碰 AR_Creator、不碰任何系统服务、不做整机操作。
# 空帧文件 /dev/shm/hud_rect.bin 永不删除（AR 探针还映射着它），只覆盖为 0 矩形空帧。
set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

LOCK=/data/local/hud/hud_watcher.lock
LOG=/data/local/hud/hud_watcher.log
EMPTY=/data/local/hud/hud_rect_empty.bin
START=/data/local/hud/start_hud.sh
START_LIGHT=/data/local/hud/start_light_capture.sh
CLEAN=/data/local/hud/cleanup_cache.sh
INTERVAL=2
MAXFAIL=5
DISCONNECT_ROUNDS=2
GRACE=15

exec 9>"$LOCK"
flock -n 9 || exit 0

log(){
  echo "$(date '+%F %T') $1" >>"$LOG"
  sz=$(wc -c <"$LOG" 2>/dev/null || echo 0)
  if [ "$sz" -gt 262144 ]; then
    tail -500 "$LOG" >"$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
  fi
}

alive(){
  for p in $(pidof "$1" 2>/dev/null); do
    st=$(cat "/proc/$p/stat" 2>/dev/null | sed 's/.*) //' | cut -c1)
    [ "$st" = "Z" ] && continue
    return 0
  done
  return 1
}

# 只读判断：手机与车机的投屏会话是否在（data 非空，或连接状态 connected/connecting）
phone_connected(){
  pi=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/phoneInstances/ 2>/dev/null)
  case "$pi" in
    *'"data":[]'*) ;;
    *'"data":['*) return 0 ;;
  esac
  se=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/smartphoneIntegrationSessions/ 2>/dev/null)
  case "$se" in *'"data":['*) return 0 ;; esac
  svc=$(curl -s --max-time 2 http://127.0.0.1:49531/phoneconnectionmanager/services/ 2>/dev/null)
  case "$svc" in
    *'"connectionState":"connected"'*|*'"connectionState":"connecting"'*) return 0 ;;
  esac
  return 1
}

# 写全透明空帧：优先让 daemon /off 自己写（内部会把 enabled 关掉并清歌词/灯），
# daemon 不在时用存的空帧回填，保证 AR 探针收到新序号后擦掉上一块画面。
blank_frame(){
  if curl -s --max-time 2 -X POST http://127.0.0.1:8100/off >/dev/null 2>&1; then
    sleep 1
    cp -f /dev/shm/hud_rect.bin "$EMPTY" 2>/dev/null
    log "清屏：daemon /off 已写空帧"
  fi
  if [ -f "$EMPTY" ]; then
    cat "$EMPTY" > /dev/shm/hud_rect.bin 2>/dev/null
    log "清屏：空帧已回填"
  fi
  # 清掉可能残留的停画/暂停标记，避免下次投放被卡住
  rm -f /dev/shm/hud_hold /tmp/hud_hold /dev/shm/hud_off /tmp/hud_off
}

stop_backend(){
  blank_frame
  sleep 1
  for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null; done
  for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null; done
  sleep 1
  for p in $(pidof light_capture 2>/dev/null) $(pidof hud_daemon 2>/dev/null); do kill -9 "$p" 2>/dev/null; done
  # 停完再确认一次空帧（防止 daemon 退出前最后又写了一帧）
  [ -f "$EMPTY" ] && cat "$EMPTY" > /dev/shm/hud_rect.bin 2>/dev/null
  rm -f /dev/shm/hud_rect.bin.tmp
  [ -x "$CLEAN" ] && "$CLEAN" >/dev/null 2>&1
  log "会话断开 → 已清屏、停后台、清缓存"
}

cleanup_and_exit(){
  blank_frame
  rm -f /tmp/hud_daemon.pid
  exit 0
}
trap 'cleanup_and_exit' TERM INT

log "watcher v4 start"
sleep "$GRACE"
fd=0; fc=0; dis=0; was_on=0

while true; do
  if phone_connected; then
    dis=0
    if alive hud_daemon; then
      fd=0
    else
      if [ "$fd" -lt "$MAXFAIL" ]; then
        fd=$((fd+1))
        log "会话已连 → 拉起 hud_daemon #$fd"
        9>&- "$START" >>"$LOG" 2>&1
      fi
    fi
    if [ -x "$START_LIGHT" ]; then
      if alive light_capture; then
        fc=0
      else
        if [ "$fc" -lt "$MAXFAIL" ]; then
          fc=$((fc+1))
          log "会话已连 → 拉起 light_capture #$fc"
          9>&- "$START_LIGHT" >>"$LOG" 2>&1
        fi
      fi
    fi
    if [ "$was_on" = "0" ]; then
      sleep 1
      if curl -s --max-time 2 -X POST http://127.0.0.1:8100/on >/dev/null 2>&1; then
        log "会话已连 → 投放开启"
        was_on=1
        fd=0; fc=0
      fi
    fi
  else
    fd=0; fc=0; was_on=0
    dis=$((dis+1))
    if [ "$dis" -ge "$DISCONNECT_ROUNDS" ]; then
      if alive hud_daemon || alive light_capture; then
        stop_backend
      fi
      dis=0
    fi
  fi
  sleep "$INTERVAL"
done
