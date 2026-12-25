#!/bin/sh
# 天气卡片常驻：安装（幂等）
# 作用：部署主脚本 + 在 /lge/app_rw/wlan/boot-root.sh 的 exit 0 前插开机钩子 + 立即拉起常驻
# 用法：sh install.sh

set -u
SRC=$(cd "$(dirname "$0")" && pwd)
DIR=/data/local/weather
BOOT=/lge/app_rw/wlan/boot-root.sh

[ -f "$SRC/weather_kick.sh" ] || { echo "FAIL: 同目录缺 weather_kick.sh"; exit 1; }
[ -f "$BOOT" ] || { echo "FAIL: 未找到 $BOOT（固件不匹配？）"; exit 1; }

mkdir -p "$DIR"
cp "$SRC/weather_kick.sh" "$DIR/weather_kick.sh"
chmod +x "$DIR/weather_kick.sh"
sh -n "$DIR/weather_kick.sh" || { echo "FAIL: weather_kick.sh 语法错误"; exit 1; }
echo "OK: 主脚本已部署到 $DIR"

[ -f "$BOOT.bak_before_weather" ] || cp "$BOOT" "$BOOT.bak_before_weather"
if grep -q "IDBOSS-WEATHER" "$BOOT"; then
  echo "OK: 开机钩子已存在，跳过写入"
else
  sed -i '/^exit 0$/i\
# >>> IDBOSS-WEATHER >>>\
( /bin/sh /data/local/weather/weather_kick.sh boot ) >>/data/local/weather/weather_kick.log 2>&1 </dev/null &\
# <<< IDBOSS-WEATHER <<<' "$BOOT"
  if sh -n "$BOOT"; then
    echo "OK: 开机钩子已写入（备份 $BOOT.bak_before_weather）"
  else
    cp "$BOOT.bak_before_weather" "$BOOT"
    echo "FAIL: boot-root.sh 语法异常，已用备份还原"
    exit 1
  fi
fi

# 先停旧实例（按 PID，不用 pkill -f 避免自杀）
for p in $(pgrep -f "weather_kick" 2>/dev/null); do
  [ "$p" = "$$" ] && continue
  kill "$p" 2>/dev/null
done
sleep 2

setsid /bin/sh "$DIR/weather_kick.sh" boot >/dev/null 2>&1 </dev/null &
sleep 4

echo "--- 当前进程 ---"
ps -ef | grep "weather_kick.sh" | grep -v grep
echo "--- 自检 ---"
/bin/sh "$DIR/weather_kick.sh" check
echo "安装完成。冷启动验收：整车下电上电，不要手点天气，90 秒内看卡片是否出温度。"
