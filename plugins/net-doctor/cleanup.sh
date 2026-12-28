#!/bin/sh
# IDBOSS ID4 联网体检：只清历史报告，不碰任何系统规则
OUTROOT=/data/idboss/state/net-doctor
[ -d "$OUTROOT" ] || { echo "没有历史报告"; exit 0; }
KEEP=$(ls -1 "$OUTROOT" 2>/dev/null | grep -E '^[0-9]{8}-[0-9]{6}$' | sort | tail -1)
for d in "$OUTROOT"/*; do
  [ -d "$d" ] || continue
  b=$(basename "$d")
  [ "$b" = "$KEEP" ] && continue
  rm -rf "$d" "$OUTROOT/$b.tar.gz" 2>/dev/null
done
echo "已清理旧报告，保留：${KEEP:-无}"
