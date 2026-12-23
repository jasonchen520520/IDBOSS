#!/bin/sh
# 只测试 HUD 显示，不产生真实红绿灯数据；驻车时看效果用。
# 用法：sh test_light.sh green 18 | red 30 | yellow 5 | off
c="$1"; s="$2"
if [ "$c" = "off" ]; then
  curl -sS -X POST http://127.0.0.1:8100/light/off
  exit 0
fi
case "$c" in red|green|yellow) ;; *) echo "颜色只能是 red/green/yellow/off"; exit 1;; esac
case "$s" in ''|*[!0-9]*) echo "秒数必须是整数"; exit 1;; esac
curl -sS -X POST -H 'Content-Type: application/json' -d "{\"color\":\"$c\",\"sec\":$s}" http://127.0.0.1:8100/light
echo