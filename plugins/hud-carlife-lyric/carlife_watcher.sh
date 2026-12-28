#!/bin/sh
# IDBOSS ID4 HUD CarLife歌词 看守 v1.0
# 只管 CarLife 手机投屏会话：连接时拉起/切换 HUD daemon（模式 0：开启 CarLife 播放轮询）、/on、
# 播放中 AR 自愈；断开后清屏停后台清缓存（若蓝牙歌词插件仍在播放则保留 daemon）。
# 红线：只启停我方 daemon；仅播放中可受控重启 arcreator.service 单服务；不碰 vw-hmi/整机。
set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

LOCK=/data/local/hud/carlife_watcher.lock
LOG=/data/local/hud/carlife_watcher.log
EMPTY=/data/local/hud/hud_rect_empty.bin
START=/data/local/hud/start_hud.sh
CLEAN=/data/local/hud/cleanup_cache.sh
INTERVAL=2
DISCONNECT_ROUNDS=2
GRACE=5
MAX_AR_ATTEMPTS=5
AR_COOLDOWN=20

. /data/local/hud/hud_common.sh

exec 9>"$LOCK"
flock -w 5 9 || exit 0

dis=0; was_on=0; last_dpid=""
ar_attempts=0; ar_last_try=0; ar_gaveup=0; paused_cleared=0

on_term(){
  log "carlife_watcher 收到 TERM/INT → 停 CarLife 投放并保持待命"
  if bt_watcher_running && bt_active; then
    :
  else
    idle_stop carlife
  fi
  was_on=0; last_dpid=""; dis=0; ar_attempts=0; ar_gaveup=0
}
trap 'on_term' TERM INT

log "carlife_watcher v1.0 start (IDBOSS ID4 HUD CarLife歌词)"
# 启动先写一帧新序号空帧：清掉上次会话留在探针里的歌词残影；若蓝牙正在播放则不抢。
skip_blank=0
carlife_playing && skip_blank=1
bt_watcher_running && bt_playing && skip_blank=1
[ "$skip_blank" = "0" ] && blank_frame || true
sleep "$GRACE"

while true; do
  if carlife_connected; then
    dis=0
    # CarLife 需要 daemon 的播放轮询：模式 0
    start_daemon_mode 0
    dpid=$(pidof hud_daemon 2>/dev/null | cut -d' ' -f1)
    if [ -n "$dpid" ] && { [ "$was_on" = "0" ] || [ "$dpid" != "$last_dpid" ]; }; then
      sleep 1
      if curl -s --max-time 2 -X POST http://127.0.0.1:8100/on >/dev/null 2>&1; then
        log "CarLife 已连 → 投放开启 (daemon=$dpid mode=0)"
        was_on=1
        last_dpid="$dpid"
        dis=0
      fi
    fi
    if carlife_playing; then
      paused_cleared=0
      ar_guard
    else
      ar_attempts=0; ar_gaveup=0
      # CarLife 会话在但没播放：清一次，别把上一首歌词留在 HUD 上
      if [ "$paused_cleared" = "0" ]; then
        if bt_watcher_running && bt_playing; then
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
    was_on=0; last_dpid=""
    ar_attempts=0; ar_gaveup=0; paused_cleared=0
    dis=$((dis+1))
    if [ "$dis" -ge "$DISCONNECT_ROUNDS" ]; then
      if bt_watcher_running && bt_active; then
        : # 蓝牙歌词插件还活跃，把 daemon 留给它
      else
        idle_stop carlife
      fi
      dis=0
    fi
  fi
  sleep "$INTERVAL"
done
