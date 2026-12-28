#!/bin/sh
# IDBOSS ID4 HUD 蓝牙歌词 看守 v1.0
# 只管手机蓝牙（A2DP 连接或蓝牙媒体播放）：拉起/切换 HUD daemon（模式 1：关闭 CarLife 轮询）、
# 拉起 bt_hud_lyric.py、/on、播放中 AR 自愈；断开后清屏停后台清缓存。
# 红线：只启停我方 daemon/bt_hud_lyric.py；仅播放中可受控重启 arcreator.service 单服务；不碰 vw-hmi/整机。
set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

LOCK=/data/local/hud/bt_watcher.lock
LOG=/data/local/hud/bt_watcher.log
EMPTY=/data/local/hud/hud_rect_empty.bin
START=/data/local/hud/start_hud.sh
CLEAN=/data/local/hud/cleanup_cache.sh
BT_SCRIPT=/data/local/hud/bt_hud_lyric.py
BT_PY=/data/idboss/py311/bin/python3
BT_LOG=/data/local/hud/bt_hud_lyric.log
INTERVAL=2
MAXFAIL=5
DISCONNECT_ROUNDS=2
GRACE=5
MAX_AR_ATTEMPTS=5
AR_COOLDOWN=20

. /data/local/hud/hud_common.sh

exec 9>"$LOCK"
flock -w 5 9 || exit 0

fd=0; btf=0; dis=0; was_on=0; last_dpid=""; paused_cleared=0
ar_attempts=0; ar_last_try=0; ar_gaveup=0

on_term(){
  log "bt_watcher 收到 TERM/INT → 停蓝牙歌词并保持待命"
  kill_bt_script
  if carlife_watcher_running && carlife_connected; then
    :
  else
    idle_stop bt
  fi
  was_on=0; last_dpid=""; fd=0; btf=0; dis=0; ar_attempts=0; ar_gaveup=0
}
trap 'on_term' TERM INT

log "bt_watcher v1.0 start (IDBOSS ID4 HUD 蓝牙歌词)"
# 启动先写一帧新序号空帧：清掉上次会话留在探针里的歌词残影，
# 不依赖 daemon 是否还活着，也不等手机连接；若另一个来源正在播放则不抢。
skip_blank=0
bt_playing && skip_blank=1
carlife_watcher_running && carlife_playing && skip_blank=1
[ "$skip_blank" = "0" ] && blank_frame || true
sleep "$GRACE"

while true; do
  if bt_active; then
    dis=0
    # 同时装了 CarLife 插件且 CarLife 真连着 → daemon 开轮询(0)；否则蓝牙独立模式关闭轮询(1)
    if carlife_watcher_running && carlife_connected; then mode=0; else mode=1; fi
    start_daemon_mode "$mode"
    if [ -x "$BT_PY" ] && [ -s "$BT_SCRIPT" ]; then
      if bt_script_running; then
        btf=0
      else
        if [ "$btf" -lt "$MAXFAIL" ]; then
          btf=$((btf+1))
          log "蓝牙已连/播放 → 拉起 bt_hud_lyric.py #$btf"
          nohup "$BT_PY" "$BT_SCRIPT" >>"$BT_LOG" 2>&1 </dev/null &
        fi
      fi
    fi
    dpid=$(pidof hud_daemon 2>/dev/null | cut -d' ' -f1)
    if [ -n "$dpid" ] && { [ "$was_on" = "0" ] || [ "$dpid" != "$last_dpid" ]; }; then
      sleep 1
      if curl -s --max-time 2 -X POST http://127.0.0.1:8100/on >/dev/null 2>&1; then
        log "蓝牙已连/播放 → 投放开启 (daemon=$dpid mode=$mode)"
        was_on=1
        last_dpid="$dpid"
        fd=0; btf=0
      fi
    fi
    if bt_playing; then
      paused_cleared=0
      ar_guard
    else
      ar_attempts=0; ar_gaveup=0
      # 蓝牙连着但没播放/已暂停：清一次，别让上一首歌词停在 HUD 上
      if [ "$paused_cleared" = "0" ]; then
        if carlife_watcher_running && carlife_playing; then
          :
        else
          blank_frame || true
        fi
        # blank_frame 已给 daemon 发 /off；恢复播放时必须重新 /on
        was_on=0
        paused_cleared=1
      fi
    fi
  else
    fd=0; btf=0; was_on=0; last_dpid=""
    ar_attempts=0; ar_gaveup=0; paused_cleared=0
    dis=$((dis+1))
    if [ "$dis" -ge "$DISCONNECT_ROUNDS" ]; then
      kill_bt_script
      if carlife_watcher_running && carlife_connected; then
        : # CarLife 活跃，保留 daemon 给它用
      else
        idle_stop bt
      fi
      dis=0
    fi
  fi
  sleep "$INTERVAL"
done
