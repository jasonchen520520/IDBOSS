#!/bin/sh
# IDBOSS 托管入口：把商店包里的最新 hud_daemon 同步到 /data/local/hud，再确保 HUD 歌词看守 v5 在跑
P=/data/idboss/plugins/hud-lyric-sync
H=/data/local/hud
D=$H/hud
W=$H/hud_watcher.sh
LOG=$H/hud_watcher.log

mkdir -p "$D" 2>/dev/null || true
if [ ! -f "$W" ] || [ ! -f "$D/hud_daemon" ]; then
  echo "$(date '+%F %T') idboss: HUD 本体未安装，请先在驻车 P 挡执行 CONFIRM=YES sh $P/install.sh" >>"$LOG"
  exit 0
fi

# 商店升级后自动把包内新 daemon 落到运行位置（只替换二进制，不动原厂注入）
if [ -f "$P/hud_daemon" ] && ! cmp -s "$P/hud_daemon" "$D/hud_daemon" 2>/dev/null; then
  if cp "$P/hud_daemon" "$D/hud_daemon.new" 2>/dev/null && chmod 755 "$D/hud_daemon.new" 2>/dev/null && mv -f "$D/hud_daemon.new" "$D/hud_daemon"; then
    echo "$(date '+%F %T') idboss: hud_daemon updated from plugin package" >>"$LOG"
    # 交给看守拉起新 daemon
    p=$(pidof hud_daemon 2>/dev/null)
    [ -n "$p" ] && kill $p 2>/dev/null || true
  else
    rm -f "$D/hud_daemon.new" 2>/dev/null || true
    echo "$(date '+%F %T') idboss: hud_daemon update failed" >>"$LOG"
  fi
fi

if ! pgrep -f "$W" >/dev/null 2>&1; then
  nohup /bin/sh "$W" >>"$LOG" 2>&1 </dev/null &
  echo "$(date '+%F %T') idboss: hud_watcher started" >>"$LOG"
fi
exit 0