#!/bin/sh
# IDBOSS ID4 HUD CarLife歌词 0.1.2 托管入口
# 蓝牙与 CarLife 共用统一看守 hud_watcher.sh v5.8（实车验证：开机、没连手机、断开都自动盖空帧清残留）
P=/data/idboss/plugins/hud-carlife-lyric
H=/data/local/hud
D=$H/hud
WATCHER=hud_watcher.sh
W=$H/$WATCHER
LOG=$H/hud_watcher.log
mkdir -p "$D" 2>/dev/null || true

if [ ! -f "$D/hud_daemon" ] || [ ! -f "$W" ] || [ ! -f "$H/start_hud.sh" ]; then
  echo "$(date '+%F %T') idboss: HUD 本体未安装，请先在驻车 P 挡执行 CONFIRM=YES sh $P/install.sh" >>"$LOG"
  exit 0
fi

changed_daemon=0; changed_bt=0; changed_w=0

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

# 本体二进制与字形表（装到 $H/hud 下）
for f in hud_daemon glyph36.gly; do
  if [ -f "$P/$f" ] && ! cmp -s "$P/$f" "$D/$f" 2>/dev/null; then
    if cp "$P/$f" "$D/$f.new" 2>/dev/null && chmod 755 "$D/$f.new" 2>/dev/null && mv -f "$D/$f.new" "$D/$f"; then
      echo "$(date '+%F %T') idboss: $f updated from plugin package" >>"$LOG"
      [ "$f" = "hud_daemon" ] && changed_daemon=1
    else
      rm -f "$D/$f.new" 2>/dev/null || true
      echo "$(date '+%F %T') idboss: $f update failed" >>"$LOG"
    fi
  fi
done

# 脚本与空帧：统一看守在 $H 下
if [ -f "$P/$WATCHER" ] && ! cmp -s "$P/$WATCHER" "$W" 2>/dev/null; then changed_w=1; fi
for f in start_hud.sh stop_hud.sh cleanup_cache.sh hud_doctor.sh boot_hud.sh hud_watcher.sh hud_rect_empty.bin; do
  copy_if_diff "$P/$f" "$H/$f" "$f" || true
done

if [ -f "$P/bt_hud_lyric.py" ]; then
  if ! cmp -s "$P/bt_hud_lyric.py" "$H/bt_hud_lyric.py" 2>/dev/null; then
    if copy_if_diff "$P/bt_hud_lyric.py" "$H/bt_hud_lyric.py" "bt_hud_lyric.py"; then changed_bt=1; fi
  fi
fi
rm -rf "$H/__pycache__" 2>/dev/null || true
chmod 755 "$H/hud_watcher.sh" "$H/start_hud.sh" "$H/stop_hud.sh" "$H/cleanup_cache.sh" "$H/hud_doctor.sh" "$H/boot_hud.sh" "$D/glyph36.gly" 2>/dev/null || true

# 清掉 0.1.1 时代的两个独立旧看守，避免与统一看守打架（本版不再用 bt_watcher.sh / carlife_watcher.sh）
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Eq "bt_watcher\.sh|carlife_watcher\.sh" && kill -9 "${p#/proc/}" 2>/dev/null || true
done
rm -f "$H/bt_watcher.sh" "$H/carlife_watcher.sh"

if [ "$changed_daemon" = "1" ]; then
  p=$(pidof hud_daemon 2>/dev/null)
  [ -n "$p" ] && kill $p 2>/dev/null || true
fi
if [ "$changed_bt" = "1" ]; then
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && kill "${p#/proc/}" 2>/dev/null || true
  done
  sleep 1
fi
if [ "$changed_w" = "1" ]; then
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "$WATCHER" && kill "${p#/proc/}" 2>/dev/null || true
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
