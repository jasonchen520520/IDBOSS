#!/bin/sh
# 开机钩子（只做 HUD 自己的准备）：
#   1) 等 /lge/app_ro 就绪后把空白欢迎图重新挂上（bind 挂载重启不保留）；
#   2) 清一次旧缓存；
#   3) 启动已安装的 HUD 歌词看守（蓝牙/CarLife 各自独立看守，没连接/没播放什么都不拉）。
# boot_hud 自己不碰 AR_Creator / 任何原厂服务；AR 自愈由看守在播放中按需做。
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

is_running(){
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "$1" && return 0
  done
  return 1
}

for w in bt_watcher.sh carlife_watcher.sh; do
  if [ -x "$D/$w" ] && ! is_running "$w"; then
    l="$D/${w%.sh}.log"
    nohup /bin/sh "$D/$w" >>"$l" 2>&1 </dev/null &
    echo "$(date '+%F %T') $w launched from boot" >>"$LOG"
  fi
done
exit 0
