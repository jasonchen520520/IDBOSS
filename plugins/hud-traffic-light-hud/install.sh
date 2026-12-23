#!/bin/sh
# ID.4 HUD 红绿灯倒计时安装（需先装 hud-lyric-sync）
# 不会重启 arcreator；安装完屏幕有 CarLife 导航红绿灯时每秒约 2.5 次抓屏识别。
set -e
[ "$(id -u)" = "0" ] || { echo "需要 root 权限"; exit 1; }
SRC=$(cd "$(dirname "$0")" && pwd)
HUD=/data/local/hud

[ -x "$HUD/hud/hud_daemon" ] || { echo "请先安装 hud-lyric-sync（缺少 $HUD/hud/hud_daemon）"; exit 1; }
[ -s "$SRC/light_capture" ] || { echo "缺少 light_capture"; exit 1; }

if [ -x "$HUD/stop_light_capture.sh" ]; then
  "$HUD/stop_light_capture.sh" >/dev/null 2>&1 || true
fi
if [ -f "$HUD/light_capture" ]; then
  cp -p "$HUD/light_capture" "$HUD/light_capture.bak_$(date +%Y%m%d_%H%M%S)" 2>/dev/null || true
fi
if [ -f "$HUD/light_capture" ]; then
  cat "$SRC/light_capture" > "$HUD/light_capture"
else
  cp "$SRC/light_capture" "$HUD/light_capture"
fi
chmod 755 "$HUD/light_capture"
[ "$(wc -c < "$SRC/light_capture")" = "$(wc -c < "$HUD/light_capture")" ] || { echo "COPY_FAIL"; exit 1; }

cat "$SRC/start_light_capture.sh" > "$HUD/start_light_capture.sh"
cat "$SRC/stop_light_capture.sh" > "$HUD/stop_light_capture.sh"
chmod 755 "$HUD/start_light_capture.sh" "$HUD/stop_light_capture.sh"

# 旧版 start_hud.sh 没有拉起红绿灯的钩子时补上
if [ -f "$HUD/start_hud.sh" ] && ! grep -q 'start_light_capture.sh' "$HUD/start_hud.sh" 2>/dev/null; then
  printf '\nif [ -x /data/local/hud/start_light_capture.sh ]; then\n  /data/local/hud/start_light_capture.sh\nfi\n' >> "$HUD/start_hud.sh"
fi

# 确认守护在跑，再开始抓屏
if ! pidof hud_daemon >/dev/null 2>&1; then
  "$HUD/start_hud.sh"
fi
"$HUD/start_light_capture.sh"
sleep 1
if pidof light_capture >/dev/null 2>&1; then
  echo "LIGHT_CAPTURE_OK pid=$(pidof light_capture | awk '{print $1}')"
  echo "提醒：只有 CarLife 导航画面里出现红绿灯才会识别；普通地图页会保持无灯。"
else
  echo "LIGHT_CAPTURE_FAIL 查看 $HUD/light_capture.log"
  exit 1
fi