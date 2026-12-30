#!/bin/sh
# 开机钩子（只做 HUD 自己的准备）：
#   1) 等 /lge/app_ro 就绪后把空白欢迎图重新挂上（bind 挂载重启不保留）；
#   2) 清一次旧缓存；
#   3) 启动 HUD 看守（它自己只看 CarLife 会话，没会话什么都不拉）。
# boot_hud 自己不碰 AR_Creator / 任何原厂服务；AR 自愈由看守在 CarLife 播放中按需做。
D=/data/local/hud
LOG=$D/boot_hud.log
TGT=/lge/app_ro/ar_creator/data/static_welcome/static_welcome_vw.png
SRC=$D/blank_welcome_1225x490.png

i=0
while [ $i -lt 30 ]; do
  grep -q ' /data ' /proc/mounts 2>/dev/null && break
  sleep 1; i=$((i+1))
done

i=0
while [ $i -lt 90 ]; do
  if [ -f "$SRC" ] && [ -e "$TGT" ]; then
    if ! grep -q "static_welcome_vw.png" /proc/mounts 2>/dev/null; then
      mount --bind "$SRC" "$TGT" 2>/dev/null && echo "$(date '+%F %T') welcome blank bind ok" >>"$LOG"
    fi
    break
  fi
  sleep 1; i=$((i+1))
done

[ -x "$D/cleanup_cache.sh" ] && "$D/cleanup_cache.sh" >/dev/null 2>&1

# v1.2：开机先盖一次空帧，把上次熄火留下的 HUD 歌词抹掉（不依赖任何后台进程）
if [ -f "$D/hud_rect_empty.bin" ]; then
  cat "$D/hud_rect_empty.bin" > /dev/shm/hud_rect.bin 2>/dev/null && echo "$(date '+%F %T') boot blank frame written" >>"$LOG"
fi

wrun=0
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] && tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "hud_watcher.sh" && wrun=1
done
if [ "$wrun" = "0" ]; then
  nohup /bin/sh "$D/hud_watcher.sh" >>"$LOG" 2>&1 </dev/null &
  echo "$(date '+%F %T') hud_watcher launched from boot" >>"$LOG"
fi
exit 0
