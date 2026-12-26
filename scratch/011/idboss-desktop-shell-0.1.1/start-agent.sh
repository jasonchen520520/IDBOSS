#!/bin/sh
# 启动/复用 8098 HMI 代理；本脚本永远以 0 退出，不阻塞 UI 启动
BASE=/data/idboss/aurora-skin
PING="$(wget -q -O - --timeout=1 http://127.0.0.1:8098/ping 2>/dev/null | tr -d '\r\n ')"
case "$PING" in
  *OK*|*ok*) exit 0 ;;
esac
JL=/lge/hmi/jvm/bin/java
[ -x "$JL" ] || JL=java
CP="$BASE/idboss-loader.jar"
[ -f /lge/hmi/jvm/lib/tools.jar ] && CP="$CP:/lge/hmi/jvm/lib/tools.jar"
nohup "$JL" -cp "$CP" idboss.agent.Launcher "$BASE/desktop-agent.jar" 8098 >>"$BASE/agent-launch.log" 2>&1 &
i=0
while [ $i -lt 8 ]; do
  sleep 0.25
  PING="$(wget -q -O - --timeout=1 http://127.0.0.1:8098/ping 2>/dev/null | tr -d '\r\n ')"
  case "$PING" in *OK*|*ok*) break ;; esac
  i=$((i+1))
done
exit 0
