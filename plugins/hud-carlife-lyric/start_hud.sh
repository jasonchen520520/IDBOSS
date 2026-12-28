#!/bin/sh
# 启动 HUD 守护（幂等）。0.4.0+：纯歌词（蓝牙/CarLife）；红绿灯抓屏已关闭。
# 支持按来源切换守护模式：HUD_DISABLE_PLAYBACK=1 只收蓝牙推送；=0 允许 CarLife 播放轮询。
cd /data/local/hud/hud || exit 1
# 两个独立插件看守可能同时调用：串行化启动/模式切换，避免拉起两个 daemon
exec 8>/tmp/hud_daemon_start.lock
flock -w 5 8 || exit 0
WANT=${HUD_DISABLE_PLAYBACK:-0}
[ "$WANT" = "1" ] || WANT=0
if pidof hud_daemon >/dev/null 2>&1; then
  p=$(pidof hud_daemon | awk '{print $1}')
  cur=0
  if [ -r "/proc/$p/environ" ] && tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | grep -q '^HUD_DISABLE_PLAYBACK=1$'; then
    cur=1
  fi
  if [ "$cur" = "$WANT" ]; then
    exit 0
  fi
  # 模式不一致才重启我方 daemon（不碰原厂服务）
  kill "$p" 2>/dev/null || true
  sleep 1
  kill -9 "$p" 2>/dev/null || true
fi
# 只清急停标记，不删帧文件：探针仍映射 /dev/shm/hud_rect.bin，删了会挂最后一句。
rm -f /dev/shm/hud_off /dev/shm/hud_hold /tmp/hud_daemon.pid
[ -x /data/local/hud/cleanup_cache.sh ] && /data/local/hud/cleanup_cache.sh >/dev/null 2>&1
# 启动 daemon 前先写一帧新序号空帧：清掉上一轮留在探针里的旧歌词，避免“没连手机前还挂着上一首”。
if [ -f /data/local/hud/hud_common.sh ]; then
  LOG=${LOG:-/data/local/hud/hud.log}
  . /data/local/hud/hud_common.sh
  blank_frame >/dev/null 2>&1 || true
fi
export HUD_BITMAP=0
export HUD_FRAME=/dev/shm/hud_rect.bin
export HUD_LYRIC_MAIN_Y=440
export HUD_DISABLE_PLAYBACK=$WANT
# 红绿灯倒计时已移除：彻底关闭抓屏识灯，不落截图、不扫屏
export HUD_CAPTURE=0
# 清屏带 / band 裁切 / 启动黑块全部关死，杜绝横贯黑带切断歌词
export HUD_NO_CLEARBAND=1
export HUD_NOBAND=1
export HUD_START_CLEAR=0
# 清掉历史版本遗留的独立抓屏进程/脚本/残留图
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null; done
rm -f /dev/shm/hud_light_cap* /dev/shm/hud_cap_* /dev/shm/hud_cap*.png
rm -f /data/local/hud/light_capture /data/local/hud/start_light_capture.sh /data/local/hud/stop_light_capture.sh
rm -rf /data/local/hud/__pycache__
# 启动前先把 hud.log 压到 512KB 以内，防止天长日久把 /data 撑满
LOG=/data/local/hud/hud.log
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 524288 ]; then
  tail -c 51200 "$LOG" > "$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
fi
nohup /data/local/hud/hud/hud_daemon >>"$LOG" 2>&1 &
echo $! > /tmp/hud_daemon.pid
