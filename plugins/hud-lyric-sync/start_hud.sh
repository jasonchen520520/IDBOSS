#!/bin/sh
# 启动歌词 HUD 守护（幂等）；若装了红绿灯包则顺带拉起 light_capture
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
export HUD_LIGHT_X=560
export HUD_LIGHT_Y=655
export HUD_LIGHT_SIZE=46
nohup /data/local/hud/hud/hud_daemon >>/data/local/hud/hud.log 2>&1 &
echo $! > /tmp/hud_daemon.pid
if [ -x /data/local/hud/start_light_capture.sh ]; then
  /data/local/hud/start_light_capture.sh
fi
