#!/bin/sh
# HUD 歌词投放看守 v5.7（2026-12-28；纯歌词：蓝牙媒体 + CarLife，红绿灯已移除）
# 做四件事：
#   1) 手机蓝牙(CarLife/A2DP)连接或蓝牙媒体播放时，按需拉起 hud_daemon / bt_hud_lyric.py 并开启投放；
#   2) 蓝牙/CarLife 都断开或停止后，先发全透明空帧清屏，再停掉我方后台并清 HUD 临时缓存；
#   3) 仅在播放中，若 AR 服务不是 active/activating，才受控重启 arcreator.service；
#   4) 收到 TERM/INT 只清屏停后台，不退出，保持待命；空闲不做任何多余动作。
# 红线：除播放中自愈 AR 单服务外，只启停我方 hud_daemon / bt_hud_lyric.py；不重启 vw-hmi、不做整机操作。
# 空帧文件 /dev/shm/hud_rect.bin 永不删除（AR 探针还映射着它），只覆盖为 0 矩形空帧。
set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

LOCK=/data/local/hud/hud_watcher.lock
LOG=/data/local/hud/hud_watcher.log
EMPTY=/data/local/hud/hud_rect_empty.bin
START=/data/local/hud/start_hud.sh
CLEAN=/data/local/hud/cleanup_cache.sh
BT_SCRIPT=/data/local/hud/bt_hud_lyric.py
BT_PY=/data/idboss/py311/bin/python3
BT_LOG=/data/local/hud/bt_hud_lyric.log
INTERVAL=2
MAXFAIL=5
DISCONNECT_ROUNDS=2
GRACE=15
MAX_AR_ATTEMPTS=5
AR_COOLDOWN=20
BT_SRC='http://[::1]:49253/audiomanagement/sources/07944a49-863c-52db-8c01-0995e3b50048'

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

alive_bt(){
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" || continue
    bpid=${p#/proc/}
    st=$(cat "/proc/$bpid/stat" 2>/dev/null | sed 's/.*) //' | cut -c1)
    [ "$st" = "Z" ] && continue
    return 0
  done
  return 1
}

# 只读判断：手机与车机的投屏/蓝牙会话是否在（data 非空，或连接状态 connected/connecting）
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

# 只读判断：蓝牙媒体源当前是否在播放
bt_playing(){
  d=$(curl -s --max-time 2 "$BT_SRC" 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$d" in
    *'"playstatus":"playing"'*) return 0 ;;
  esac
  return 1
}

# 受控自愈 AR 单服务：只在蓝牙/CarLife 播放中调用，绝不触发整机重启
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
    log "AR=$st 已连续重启 ${MAX_AR_ATTEMPTS} 次仍未恢复，暂停重试（等暂停播放/断开后再重置）"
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
  log "播放中但 AR=$st → 受控重启 arcreator.service #$ar_attempts"
  systemctl reset-failed arcreator.service >>"$LOG" 2>&1
  systemctl restart arcreator.service >>"$LOG" 2>&1
}

# 写全透明空帧：优先让 daemon /off 自己写，daemon 不在时用存的空帧回填。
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
  rm -f /dev/shm/hud_hold /tmp/hud_hold /dev/shm/hud_off /tmp/hud_off
}

stop_backend(){
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && kill "${p#/proc/}" 2>/dev/null || true
  done
  for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
  sleep 1
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && kill -9 "${p#/proc/}" 2>/dev/null || true
  done
  for p in $(pidof hud_daemon 2>/dev/null); do kill -9 "$p" 2>/dev/null || true; done
  rm -f /tmp/hud_daemon.pid /tmp/bt_hud_lyric.pid
  [ -f "$EMPTY" ] && cat "$EMPTY" > /dev/shm/hud_rect.bin 2>/dev/null
  rm -f /dev/shm/hud_rect.bin.tmp
  rm -rf /data/local/hud/__pycache__
  [ -x "$CLEAN" ] && "$CLEAN" >/dev/null 2>&1
  log "断开/停止 → 已清屏、停后台、清缓存"
}

fd=0; fc=0; btf=0; dis=0; was_on=0; last_dpid=""
ar_attempts=0; ar_last_try=0; ar_gaveup=0

on_term(){
  log "watcher 收到 TERM/INT → 清屏停后台并保持待命"
  stop_backend
  was_on=0; last_dpid=""; fd=0; btf=0; dis=0; ar_attempts=0; ar_gaveup=0
}
trap 'on_term' TERM INT

log "watcher v5.7 start (lyric only; red-light removed; BT+CarLife)"
sleep "$GRACE"

while true; do
  active=0
  if phone_connected; then active=1; fi
  if bt_playing; then active=1; fi

  if [ "$active" = "1" ]; then
    dis=0
    if alive hud_daemon; then
      fd=0
    else
      if [ "$fd" -lt "$MAXFAIL" ]; then
        fd=$((fd+1))
        log "蓝牙/CarLife 已连 → 拉起 hud_daemon #$fd"
        9>&- "$START" >>"$LOG" 2>&1
      fi
    fi
    if [ -x "$BT_PY" ] && [ -s "$BT_SCRIPT" ]; then
      if alive_bt; then
        btf=0
      else
        if [ "$btf" -lt "$MAXFAIL" ]; then
          btf=$((btf+1))
          log "蓝牙/CarLife 已连 → 拉起 bt_hud_lyric.py #$btf"
          nohup "$BT_PY" "$BT_SCRIPT" >>"$BT_LOG" 2>&1 </dev/null &
        fi
      fi
    fi
    dpid=$(pidof hud_daemon 2>/dev/null | cut -d' ' -f1)
    if [ -n "$dpid" ] && { [ "$was_on" = "0" ] || [ "$dpid" != "$last_dpid" ]; }; then
      sleep 1
      if curl -s --max-time 2 -X POST http://127.0.0.1:8100/on >/dev/null 2>&1; then
        log "蓝牙/CarLife 已连 → 投放开启 (daemon=$dpid)"
        was_on=1
        last_dpid="$dpid"
        fd=0; btf=0
      fi
    fi
    if phone_playing || bt_playing; then
      ar_guard
    else
      ar_attempts=0; ar_gaveup=0
    fi
  else
    fd=0; btf=0; was_on=0; last_dpid=""
    ar_attempts=0; ar_gaveup=0
    dis=$((dis+1))
    if [ "$dis" -ge "$DISCONNECT_ROUNDS" ]; then
      if alive hud_daemon || alive_bt; then
        stop_backend
      fi
      dis=0
    fi
  fi
  sleep "$INTERVAL"
done