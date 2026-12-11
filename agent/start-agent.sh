#!/bin/sh
# IDBOSS 代理装载：挂进 HMI 进程，开控制口 8097
B=/data/idboss/agent
[ -d /tmp/swdlusb/idboss/agent ] && B=/tmp/swdlusb/idboss/agent
JAVA=/lge/hmi/jvm/bin/java
TOOLS=/lge/hmi/jvm/lib/tools.jar

echo "== IDBOSS agent =="
[ -x "$JAVA" ] || { echo "没有 $JAVA"; exit 2; }
[ -f "$TOOLS" ] || { echo "没有 $TOOLS"; exit 3; }
[ -f "$B/idboss-agent.jar" ] || { echo "没有 agent jar"; exit 4; }

mkdir -p /data/idboss/agent
cp -f "$B/idboss-agent.jar" "$B/idboss-loader.jar" /data/idboss/agent/ 2>/dev/null

"$JAVA" -cp "/data/idboss/agent/idboss-loader.jar:$TOOLS" idboss.agent.Launcher /data/idboss/agent/idboss-agent.jar 8097
rc=$?
echo "Launcher 退出码 $rc"
sleep 2

P() { curl -s --max-time 4 "http://127.0.0.1:8097$1"; echo ""; }
echo "-- ping  --"; P /ping
echo "-- status--"; P /status
echo "-- keys  --"; P /keys

# 想开"语音键弹 360"，取消下一行注释（先跑 /keys 看清键名，再改 filter）
# P "/key?on=1&action=cam360:REAR&filter=voice,speech"
exit $rc