#!/bin/sh
# IDBOSS ID4 HUD CarLife歌词 0.1.0 托管入口
P=/data/idboss/plugins/hud-carlife-lyric
H=/data/local/hud
D=$H/hud
WATCHER=carlife_watcher.sh
W=$H/$WATCHER
LOG=$H/$(basename "$WATCHER" .sh).log
mkdir -p "$D" 2>/dev/null || true
if [ ! -f "$D/hud_daemon" ] || [ ! -f "$H/hud_common.sh" ] || [ ! -f "$H/start_hud.sh" ]; then
  echo "$(date '+%F %T') idboss: HUD 本体未安装，请先在驻车 P 挡执行 CONFIRM=YES sh $P/install.sh" >>"$LOG"
  exit 0
fi

changed_daemon=0
changed_bt=0
changed_w=0

copy_if_diff(){
  src=$1; dst=$2; tag=$3
  [ -f "$src" ] || return 0
  if ! cmp -s "$src" "$dst" 2>/dev/null; then
    if cp "$src" "$dst.new" 2>/dev/null && chmod 755 "$dst.new" 2>/dev/null && mv -f "$dst.new" "$dst"; then
      echo "$(date '+%F %T') idboss: $tag updated from plugin package" >>"$LOG"
      return 0
    else
      rm -f "$dst.new" 2>/dev/null || true
      echo "$(date '+%F %T') idboss: $tag update failed" >>"$LOG"
      return 1
    fi
  fi
  return 2
}

if [ -f "$P/hud_daemon" ] && ! cmp -s "$P/hud_daemon" "$D/hud_daemon" 2>/dev/null; then
  if cp "$P/hud_daemon" "$D/hud_daemon.new" 2>/dev/null && chmod 755 "$D/hud_daemon.new" 2>/dev/null && mv -f "$D/hud_daemon.new" "$D/hud_daemon"; then
    echo "$(date '+%F %T') idboss: hud_daemon updated from plugin package" >>"$LOG"
    changed_daemon=1
  else
    rm -f "$D/hud_daemon.new" 2>/dev/null || true
    echo "$(date '+%F %T') idboss: hud_daemon update failed" >>"$LOG"
  fi
fi

for f in start_hud.sh cleanup_cache.sh stop_hud.sh hud_common.sh hud_doctor.sh boot_hud.sh; do
  copy_if_diff "$P/$f" "$H/$f" "$f" || true
done

if [ -f "$P/bt_hud_lyric.py" ]; then
  if ! cmp -s "$P/bt_hud_lyric.py" "$H/bt_hud_lyric.py" 2>/dev/null; then
    if copy_if_diff "$P/bt_hud_lyric.py" "$H/bt_hud_lyric.py" "bt_hud_lyric.py"; then changed_bt=1; fi
  fi
fi

if [ -f "$P/$WATCHER" ] && ! cmp -s "$P/$WATCHER" "$W" 2>/dev/null; then
  if copy_if_diff "$P/$WATCHER" "$W" "$WATCHER"; then changed_w=1; fi
fi
rm -rf "$H/__pycache__" 2>/dev/null || true

# 清掉旧合并看守 hud_watcher.sh，避免与两个独立看守打架
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "hud_watcher.sh" && kill -9 "${p#/proc/}" 2>/dev/null || true
done
rm -f "$H/hud_watcher.sh"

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
if [ "$changed_w" = "1" ]; then
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "$WATCHER" && kill -9 "${p#/proc/}" 2>/dev/null || true
  done
  sleep 1
fi

wrun=0
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "$WATCHER" && wrun=1
done
if [ "$wrun" = "0" ]; then
  nohup /bin/sh "$W" >>"$LOG" 2>&1 </dev/null &
  echo "$(date '+%F %T') idboss: $WATCHER started" >>"$LOG"
fi
exit 0
