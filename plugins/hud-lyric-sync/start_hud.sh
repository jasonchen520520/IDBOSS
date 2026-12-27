#!/bin/sh
# 启动 HUD 守护（幂等）。0.2.0 起抓屏识灯已内置在 hud_daemon，不再另起 light_capture。
cd /data/local/hud/hud || exit 1
if pidof hud_daemon >/dev/null 2>&1; then
  exit 0
fi
# 只清急停标记，不删帧文件：探针仍映射 /dev/shm/hud_rect.bin，删了会挂最后一句。
rm -f /dev/shm/hud_off /dev/shm/hud_hold /tmp/hud_daemon.pid
[ -x /data/local/hud/cleanup_cache.sh ] && /data/local/hud/cleanup_cache.sh >/dev/null 2>&1
export HUD_BITMAP=0
export HUD_FRAME=/dev/shm/hud_rect.bin
export HUD_LYRIC_MAIN_Y=440
# 0.1.11：红绿灯徽标放在数表(0 km/h)同一行右侧，实心绿牌 + 深色数字
export HUD_LIGHT_X=700
export HUD_LIGHT_Y=580
export HUD_LIGHT_SIZE=70
export HUD_LIGHT_STRETCH=100
export HUD_LIGHT_STYLE=chip
# 0.1.11：清屏带 / band 裁切 / 启动黑块全部关死，杜绝横贯黑带切断徽标
export HUD_NO_CLEARBAND=1
export HUD_NOBAND=1
export HUD_START_CLEAR=0
# 0.2.0：抓屏识灯内置（HUD_CAPTURE=1 默认开），截图只走 /dev/shm 用完即删
export HUD_CAPTURE=1
export HUD_CAPTURE_INTERVAL_MS=600
export HUD_CAPTURE_IDLE_MS=1200
export HUD_CAPTURE_MAX_MS=2000
export HUD_CAPTURE_WARMUP_MS=5000
# ROI 先不设（全屏找灯，最稳）；上车看清灯在画面哪块后再收紧，例如 0,300,1560,400
# export HUD_CAPTURE_ROI=0,300,1560,400
export HUD_CAPTURE_DEBUG=0
# 先清掉历史版本遗留的独立抓屏进程与脚本
for p in $(pidof light_capture 2>/dev/null); do kill "$p" 2>/dev/null; done
rm -f /dev/shm/hud_light_cap* /dev/shm/hud_cap_*
rm -f /data/local/hud/light_capture /data/local/hud/start_light_capture.sh /data/local/hud/stop_light_capture.sh
# 启动前先把 hud.log 压到 512KB 以内，防止天长日久把 /data 撑满
LOG=/data/local/hud/hud.log
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 524288 ]; then
  tail -c 51200 "$LOG" > "$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
fi
nohup /data/local/hud/hud/hud_daemon >>"$LOG" 2>&1 &
echo $! > /tmp/hud_daemon.pid
# 确保看守也在跑（hmiroot 每次启动都会调本脚本；boot_hud 偶尔没起来时这里兜底）
wrun=0
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] && tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "hud_watcher.sh" && wrun=1
done
if [ -x /data/local/hud/hud_watcher.sh ] && [ "$wrun" = "0" ]; then
  nohup /bin/sh /data/local/hud/hud_watcher.sh >>/data/local/hud/hud_watcher.log 2>&1 </dev/null &
fi
