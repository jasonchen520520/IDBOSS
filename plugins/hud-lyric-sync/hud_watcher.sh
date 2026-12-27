#!/bin/sh
# HUD 歌词/红绿灯投放看守 v5.1（2026-12-27）
# 做四件事：
#   1) 手机 CarLife 会话连上时，按需拉起我方 hud_daemon / light_capture 并开启投放；
#   2) 会话断开时，先发全透明空帧清屏，再停掉我方后台并清 HUD 临时缓存；
#   3) 仅在「CarLife 已连且 playbackState=playing」时，若 AR 服务不是 active/activating，
#      才受控重启 arcreator.service（先确认 FailureAction=none，单服务重启，绝不 reboot）；
#   4) 没连 CarLife/没放歌的空闲时间只做只读探测，绝不拉起任何东西，绝不动原厂服务。
# 红线：除播放中自愈 AR 单服务外，只启停我方 hud_daemon / light_capture；不重启 vw-hmi、不做整机操作。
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
MAX_AR_ATTEMPTS=5
AR_COOLDOWN=20

exec 9>"$LOCK"
flock -w 5 9 || exit 0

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
  pi=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/phoneInstances/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$pi" in
    *'"data":[]'*) ;;
    *'"data":['*) return 0 ;;
  esac
  se=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/smartphoneIntegrationSessions/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$se" in *'"data":[]'*) ;; *'"data":['*) return 0 ;; esac
  svc=$(curl -s --max-time 2 http://127.0.0.1:49531/phoneconnectionmanager/services/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$svc" in
    *'"connectionstate":"connected"'*|*'"connectionstate":"connecting"'*) return 0 ;;
  esac
  return 1
}

# 只读判断：CarLife 当前是否真的在播放歌曲（不是仅连接/暂停）
phone_playing(){
  se=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/smartphoneIntegrationSessions/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$se" in
    *'"playbackstate":"playing"'*) return 0 ;;
  esac
  return 1
}

# 受控自愈 AR 单服务：只在 CarLife 播放中调用，绝不触发整机重启
ar_guard(){
  now=$(date +%s 2>/dev/null || echo 0)
  st=$(systemctl is-active arcreator.service 2>/dev/null || true)
  case "$st" in
    active)
      apid=$(systemctl show -p MainPID --value arcreator.service 2>/dev/null | head -n 1 | tr -d ' \r\n')
      if [ -n "$apid" ] && [ "$apid" != "0" ] && [ -r "/proc/$apid/maps" ]; then
        if ! grep -q 'libar_probe.so' "/proc/$apid/maps" 2>/dev/null; then
          st="active-no-probe"
        else
          ar_gaveup=0
          return 0
        fi
      else
        ar_gaveup=0
        return 0
      fi
      ;;
    activating|deactivating|reloading)
      ar_gaveup=0
      return 0
      ;;
  esac
  if [ "$ar_gaveup" = "1" ]; then
    return 0
  fi
  if [ "$ar_attempts" -ge "$MAX_AR_ATTEMPTS" ]; then
    ar_gaveup=1
    log "AR=$st 已连续重启 ${MAX_AR_ATTEMPTS} 次仍未恢复，暂停重试（等暂停播放/断开 CarLife 后再重置）"
    return 0
  fi
  if [ $((now - ar_last_try)) -lt "$AR_COOLDOWN" ]; then
    return 0
  fi
  fa=$(systemctl show arcreator.service -p FailureAction --value 2>/dev/null | head -n 1 | tr -d ' \r\n')
  if [ "$fa" != "none" ]; then
    ar_gaveup=1
    log "安全拦截：AR FailureAction=$fa（不是 none），拒绝重启以免触发整机重启"
    return 0
  fi
  ar_attempts=$((ar_attempts + 1))
  ar_last_try=$now
  log "CarLife 播放中但 AR=$st → 受控重启 arcreator.service #$ar_attempts"
  systemctl reset-failed arcreator.service >>"$LOG" 2>&1
  systemctl restart arcreator.service >>"$LOG" 2>&1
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

log "watcher v5.1 start"
sleep "$GRACE"
fd=0; fc=0; dis=0; was_on=0; last_dpid=""
ar_attempts=0; ar_last_try=0; ar_gaveup=0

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
    dpid=$(pidof hud_daemon 2>/dev/null | cut -d' ' -f1)
    if [ -n "$dpid" ] && { [ "$was_on" = "0" ] || [ "$dpid" != "$last_dpid" ]; }; then
      sleep 1
      if curl -s --max-time 2 -X POST http://127.0.0.1:8100/on >/dev/null 2>&1; then
        log "会话已连 → 投放开启 (daemon=$dpid)"
        was_on=1
        last_dpid="$dpid"
        fd=0; fc=0
      fi
    fi
    if phone_playing; then
      ar_guard
    else
      ar_attempts=0; ar_gaveup=0
    fi
  else
    fd=0; fc=0; was_on=0; last_dpid=""
    ar_attempts=0; ar_gaveup=0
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