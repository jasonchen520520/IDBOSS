#!/bin/sh
# IDBOSS HUD 歌词公共函数（蓝牙歌词 / CarLife歌词 两个守望脚本共用）
# 调用方需先定义 LOG；START/EMPTY/CLEAN 可覆盖。
EMPTY=${EMPTY:-/data/local/hud/hud_rect_empty.bin}
FRAME=${FRAME:-/dev/shm/hud_rect.bin}
START=${START:-/data/local/hud/start_hud.sh}
CLEAN=${CLEAN:-/data/local/hud/cleanup_cache.sh}
BT_SRC='http://[::1]:49253/audiomanagement/sources/07944a49-863c-52db-8c01-0995e3b50048'

log(){
  echo "$(date '+%F %T') $1" >>"$LOG"
  sz=$(wc -c <"$LOG" 2>/dev/null || echo 0)
  if [ "$sz" -gt 131072 ]; then
    tail -c 32768 "$LOG" >"$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
  fi
}

alive_name(){
  pat=$1
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    cmd=$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null || true)
    case "$cmd" in
      *"$pat"*)
        bp=${p#/proc/}
        st=$(cat "/proc/$bp/stat" 2>/dev/null | sed 's/.*) //' | cut -c1)
        [ "$st" = "Z" ] && continue
        return 0
        ;;
    esac
  done
  return 1
}

bt_watcher_running(){ alive_name "bt_watcher.sh"; }
carlife_watcher_running(){ alive_name "carlife_watcher.sh"; }
bt_script_running(){ alive_name "bt_hud_lyric.py"; }

bt_connected(){
  svc=$(curl -s --max-time 2 http://127.0.0.1:49531/phoneconnectionmanager/services/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$svc" in
    *'"connectionstate":"connected"'*|*'"connectionstate":"connecting"'*) return 0 ;;
  esac
  return 1
}

bt_playing(){
  d=$(curl -s --max-time 2 "$BT_SRC" 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$d" in
    *'"playstatus":"playing"'*) return 0 ;;
  esac
  return 1
}

bt_active(){
  bt_connected && return 0
  bt_playing && return 0
  return 1
}

carlife_connected(){
  pi=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/phoneInstances/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$pi" in
    *'"data":[]'*) ;;
    *'"data":['*) return 0 ;;
  esac
  se=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/smartphoneIntegrationSessions/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$se" in
    *'"data":[]'*) ;;
    *'"data":['*) return 0 ;;
  esac
  return 1
}

carlife_playing(){
  se=$(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/smartphoneIntegrationSessions/ 2>/dev/null | tr -d ' \t\r\n' | tr 'A-Z' 'a-z')
  case "$se" in
    *'"playbackstate":"playing"'*) return 0 ;;
  esac
  return 1
}

# 按模式拉起/切换 daemon：0=允许 CarLife 轮询（蓝牙可同时推送），1=只收蓝牙推送
start_daemon_mode(){
  export HUD_DISABLE_PLAYBACK="$1"
  if [ -x "$START" ]; then
    "$START" >>"$LOG" 2>&1 || true
  fi
}

# 直接写一帧“序号递增的空帧”，不依赖 daemon 活着，也不复用旧空帧的序号。
# 探针按 seq 判断新帧；旧版复制 EMPTY 会因 seq 相同被忽略，导致歌词一直留在玻璃上。
write_empty_frame(){
  seq=$(dd if="$FRAME" bs=1 skip=4 count=4 2>/dev/null | od -An -tu4 2>/dev/null | tr -d ' \t\r\n')
  case "$seq" in ''|*[!0-9]*) seq=0 ;; esac
  seq=$(( (seq + 1) % 4294967296 ))
  b0=$((seq % 256)); b1=$(( (seq / 256) % 256 )); b2=$(( (seq / 65536) % 256 )); b3=$(( (seq / 16777216) % 256 ))
  tmp="${FRAME}.empty.$$"
  {
    printf 'HUDR'
    printf "\\$(printf '%03o' "$b0")"
    printf "\\$(printf '%03o' "$b1")"
    printf "\\$(printf '%03o' "$b2")"
    printf "\\$(printf '%03o' "$b3")"
    printf '\000\000\000\000'
  } > "$tmp" 2>/dev/null || return 1
  cat "$tmp" > "$FRAME" 2>/dev/null || cp -f "$tmp" "$FRAME" 2>/dev/null || { rm -f "$tmp"; return 1; }
  rm -f "$tmp"
  cp -f "$FRAME" "$EMPTY" 2>/dev/null || true
  return 0
}

blank_frame(){
  if curl -s --max-time 2 -X POST http://127.0.0.1:8100/off >/dev/null 2>&1; then
    sleep 1
    log "清屏：daemon /off 已写空帧"
  fi
  if write_empty_frame; then
    log "清屏：已写递增序号空帧"
  fi
  rm -f /dev/shm/hud_hold /tmp/hud_hold /dev/shm/hud_off /tmp/hud_off
}

kill_bt_script(){
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && kill "${p#/proc/}" 2>/dev/null || true
  done
  sleep 1
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && kill -9 "${p#/proc/}" 2>/dev/null || true
  done
  rm -f /tmp/bt_hud_lyric.pid
}

stop_all_idle(){
  log "无来源播放/连接 → 清屏、停后台、清缓存"
  kill_bt_script
  if curl -s --max-time 2 -X POST http://127.0.0.1:8100/off >/dev/null 2>&1; then
    sleep 1
    cp -f /dev/shm/hud_rect.bin "$EMPTY" 2>/dev/null || true
  fi
  for p in $(pidof hud_daemon 2>/dev/null); do kill "$p" 2>/dev/null || true; done
  sleep 1
  for p in $(pidof hud_daemon 2>/dev/null); do kill -9 "$p" 2>/dev/null || true; done
  write_empty_frame || true
  rm -f /tmp/hud_daemon.pid /dev/shm/hud_rect.bin.tmp
  rm -rf /data/local/hud/__pycache__
  [ -x "$CLEAN" ] && "$CLEAN" >/dev/null 2>&1 || true
}

# 空闲收尾（带锁并在锁内再次确认另一个来源也不活跃）
# 参数 bt|carlife 表示调用方来源
idle_stop(){
  who=$1
  (
    exec 8>/data/local/hud/idle_stop.lock
    flock -w 5 8 || exit 0
    if [ "$who" = "bt" ]; then
      if carlife_watcher_running && carlife_connected; then exit 0; fi
    else
      if bt_watcher_running && bt_active; then exit 0; fi
    fi
    stop_all_idle
  )
}

# 受控自愈 AR 单服务：只在播放中调用，绝不触发整机重启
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
  if [ "$ar_gaveup" = "1" ]; then return 0; fi
  if [ "$ar_attempts" -ge "$MAX_AR_ATTEMPTS" ]; then
    ar_gaveup=1
    log "AR=$st 已连续重启 ${MAX_AR_ATTEMPTS} 次仍未恢复，暂停重试（等暂停/断开后再重置）"
    return 0
  fi
  if [ $((now - ar_last_try)) -lt "$AR_COOLDOWN" ]; then return 0; fi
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
