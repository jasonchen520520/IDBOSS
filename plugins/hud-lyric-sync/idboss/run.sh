#!/bin/sh
# IDBOSS HUD 歌词同步 0.4.0 托管入口
# 把商店包里的最新 daemon / 脚本 / 蓝牙歌词脚本同步到 /data/local/hud，再确保歌词看守 v5.7 在跑。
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

changed_daemon=0
changed_bt=0
changed_watcher=0

# 只替换二进制，不动原厂注入
if [ -f "$P/hud_daemon" ] && ! cmp -s "$P/hud_daemon" "$D/hud_daemon" 2>/dev/null; then
  if cp "$P/hud_daemon" "$D/hud_daemon.new" 2>/dev/null && chmod 755 "$D/hud_daemon.new" 2>/dev/null && mv -f "$D/hud_daemon.new" "$D/hud_daemon"; then
    echo "$(date '+%F %T') idboss: hud_daemon updated from plugin package" >>"$LOG"
    changed_daemon=1
  else
    rm -f "$D/hud_daemon.new" 2>/dev/null || true
    echo "$(date '+%F %T') idboss: hud_daemon update failed" >>"$LOG"
  fi
fi

# 运行脚本与蓝牙歌词脚本（原子替换）
for f in start_hud.sh cleanup_cache.sh stop_hud.sh bt_hud_lyric.py; do
  if [ -f "$P/$f" ] && ! cmp -s "$P/$f" "$H/$f" 2>/dev/null; then
    if cp "$P/$f" "$H/$f.new" 2>/dev/null && chmod 755 "$H/$f.new" 2>/dev/null && mv -f "$H/$f.new" "$H/$f"; then
      echo "$(date '+%F %T') idboss: $f updated from plugin package" >>"$LOG"
      [ "$f" = "bt_hud_lyric.py" ] && changed_bt=1
    else
      rm -f "$H/$f.new" 2>/dev/null || true
      echo "$(date '+%F %T') idboss: $f update failed" >>"$LOG"
    fi
  fi
done

# 看守本身更新时，重启看守让它加载新逻辑；-9 因为 v5.7 收到 TERM 会保持待命不退出
if [ -f "$P/hud_watcher.sh" ] && ! cmp -s "$P/hud_watcher.sh" "$W" 2>/dev/null; then
  if cp "$P/hud_watcher.sh" "$W.new" 2>/dev/null && chmod 755 "$W.new" 2>/dev/null && mv -f "$W.new" "$W"; then
    echo "$(date '+%F %T') idboss: hud_watcher.sh updated from plugin package" >>"$LOG"
    changed_watcher=1
  else
    rm -f "$W.new" 2>/dev/null || true
    echo "$(date '+%F %T') idboss: hud_watcher.sh update failed" >>"$LOG"
  fi
fi
rm -rf "$H/__pycache__" 2>/dev/null || true

if [ "$changed_daemon" = "1" ]; then
  p=$(pidof hud_daemon 2>/dev/null)
  [ -n "$p" ] && kill $p 2>/dev/null || true
fi
if [ "$changed_bt" = "1" ]; then
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && kill "${p#/proc/}" 2>/dev/null || true
  done
fi
if [ "$changed_watcher" = "1" ]; then
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "hud_watcher.sh" && kill -9 "${p#/proc/}" 2>/dev/null || true
  done
  sleep 1
fi

wrun=0
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "hud_watcher.sh" && wrun=1
done
if [ "$wrun" = "0" ]; then
  nohup /bin/sh "$W" >>"$LOG" 2>&1 </dev/null &
  echo "$(date '+%F %T') idboss: hud_watcher started" >>"$LOG"
fi
exit 0