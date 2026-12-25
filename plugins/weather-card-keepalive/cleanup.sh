#!/bin/sh
# 天气卡片常驻：清理 / 回滚
# 作用：停常驻 + 从 boot-root.sh 抹掉钩子 + 还原被改过的 DNS
# 用法：sh cleanup.sh

set -u
DIR=/data/local/weather
BOOT=/lge/app_rw/wlan/boot-root.sh

for p in $(pgrep -f "weather_kick" 2>/dev/null); do
  [ "$p" = "$$" ] && continue
  kill "$p" 2>/dev/null
done
sleep 2
echo "OK: 常驻已停止"

if [ -f "$BOOT" ] && grep -q "IDBOSS-WEATHER" "$BOOT"; then
  sed -i '/# >>> IDBOSS-WEATHER >>>/,/# <<< IDBOSS-WEATHER <<</d' "$BOOT"
  if sh -n "$BOOT"; then
    echo "OK: 开机钩子已移除"
  else
    cp "$BOOT.bak_before_weather" "$BOOT" 2>/dev/null
    echo "WARN: 钩子移除后语法异常，已用备份还原"
  fi
else
  echo "OK: 无开机钩子，跳过"
fi

if [ -f "$DIR/resolv.conf.bak" ]; then
  cp "$DIR/resolv.conf.bak" /etc/resolv.conf && echo "OK: DNS 已还原为备份版本"
else
  echo "OK: 无 DNS 备份，未动 /etc/resolv.conf"
fi

echo "清理完成。车机行为已回原厂：需要人手点天气 App 才会出数据。"
