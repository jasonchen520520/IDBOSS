#!/bin/sh
# IDBOSS ID4 语音扩展包 0.3.5
# 只启动本插件自己的二进制；不改原厂语音、不杀原厂服务、不重启车机。
P=/data/idboss/plugins/voice-expand
[ -x "$P/bin/voice-expand" ] || chmod 755 "$P/bin/voice-expand" 2>/dev/null
if [ -f "$P/rules.json" ]; then
  exec "$P/bin/voice-expand" -poll 40ms -rules "$P/rules.json" -listen 127.0.0.1:47700 -hud http://127.0.0.1:8100
fi
exec "$P/bin/voice-expand" -poll 40ms -listen 127.0.0.1:47700 -hud http://127.0.0.1:8100
