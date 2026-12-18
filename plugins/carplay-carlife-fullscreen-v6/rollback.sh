#!/bin/sh
# 一键回退：停止 watcher、移除开机钩子、（如有）还原原厂 viewhandler.jar
# 用法：sh /vw/carplay-fs/rollback.sh   然后重启车机
# 本方案不替换原厂 JAR，第 3 步通常会跳过。
set -u

FS=/vw/carplay-fs
BOOT=/vw/hmiroot.sh
JAR=/vw/hmi/Resources/skin1/viewhandler.jar
STOCK=/vw/hmi/Resources/skin1/viewhandler.jar.bak-20261211

echo "[1/4] 停止 watcher"
if [ -f "$FS/watch.pid" ]; then
  kill -9 "$(cat "$FS/watch.pid" 2>/dev/null)" 2>/dev/null
fi
# 只匹配以 watch.sh 结尾的进程，避免误杀提到路径的 shell
for p in $(ps -eo pid,args 2>/dev/null | awk '$NF ~ /(^|\/)watch\.sh$/ {print $1}'); do
  kill -9 "$p" 2>/dev/null
done
rm -f "$FS/watch.pid"

echo "[2/4] 移除开机钩子"
if grep -q "carplay-fullscreen-hook" "$BOOT" 2>/dev/null; then
  [ -f "$BOOT.rollback-save" ] || cp -p "$BOOT" "$BOOT.rollback-save"
  awk '
    /# >>> carplay-fullscreen-hook/ { skip = 1; next }
    /# <<< carplay-fullscreen-hook/ { skip = 0; next }
    !skip { print }
  ' "$BOOT.rollback-save" > "$BOOT.new" && mv "$BOOT.new" "$BOOT" && chmod 755 "$BOOT"
  echo "      剩余标记数：$(grep -c carplay-fullscreen-hook "$BOOT" 2>/dev/null || echo 0)"
else
  echo "      未发现钩子，跳过"
fi

echo "[3/4] 检查原厂 viewhandler.jar"
if [ -f "$STOCK" ] && [ -f "$JAR" ]; then
  cur=$(sha256sum "$JAR" | cut -d' ' -f1)
  org=$(sha256sum "$STOCK" | cut -d' ' -f1)
  if [ "$cur" = "$org" ]; then
    echo "      已是原厂版本，无需还原"
  else
    cp -p "$STOCK" "$JAR.restore" && mv "$JAR.restore" "$JAR"
    echo "      已还原：$(sha256sum "$JAR" | cut -d' ' -f1)"
  fi
else
  echo "      未发现替换记录（本方案不改 JAR），跳过"
fi

echo "[4/4] 校验开机脚本语法"
sh -n "$BOOT" && echo "      sh -n OK"
sync
echo
echo "回滚完成。重启车机后恢复原厂行为。"
echo "守护进程已应用的几何会在 HMI 重启时自然恢复。"
echo "如需彻底删除运行时目录：rm -rf $FS"
