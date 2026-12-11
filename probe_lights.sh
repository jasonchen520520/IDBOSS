#!/bin/sh
# IDBOSS 只读体检：红绿灯通道 / 语音闸门 / 遮阳帘与音量接口
# 车机执行：sh /tmp/swdlusb/idboss/probe_lights.sh
# 结果写到 U 盘 LIGHTS.txt，也会打印到屏幕
# 默认只读；加 --act 才做一次遮阳帘开关实测（会真的动窗帘）

OUT=/tmp/swdlusb/LIGHTS.txt
[ -d /tmp/swdlusb ] || OUT=/tmp/LIGHTS.txt
ACT=0
[ "$1" = "--act" ] && ACT=1

: > "$OUT" 2>/dev/null
say() { echo "$*" | tee -a "$OUT"; }

say "===== IDBOSS LIGHTS PROBE $(date) ====="

# 1. HMI 进程
PID=$(ps -ef 2>/dev/null | grep -E "de\.vw\.mib\.MIBMain|bench\.platform\.BenchPlatform" | grep -v grep | awk '{print $2}' | head -1)
say "HMI_PID=${PID:-none}"

# 2. 导航与在线服务进程
say "--- 相关进程 ---"
ps -ef 2>/dev/null | grep -iE "navi|dsi|traffic|speech|asr|vr" | grep -v grep | awk '{print $2, $8, $9, $10}' | head -12 | tee -a "$OUT"

# 3. 导航二进制里有没有红绿灯逻辑
say "--- 导航二进制红绿灯线索 ---"
for f in /data/lge/navi/navicore /lge/app_ro/bin/*navi* ; do
  [ -f "$f" ] || continue
  n1=$(grep -ac "trafficLight" "$f" 2>/dev/null)
  n2=$(grep -ac "TrafficLight" "$f" 2>/dev/null)
  n3=$(grep -ac "红绿灯" "$f" 2>/dev/null)
  say "$f trafficLight=${n1:-0} TrafficLight=${n2:-0} 红绿灯=${n3:-0}"
done

# 4. DSI 侧有没有红绿灯服务商（socket 与库）
say "--- DSI 线索 ---"
ls -1 /lge/app_ro/lib 2>/dev/null | grep -iE "dsi|online" | head -8 | tee -a "$OUT"
ls -1 /data/lge 2>/dev/null | head -8 | tee -a "$OUT"

# 5. 音频音量接口（音量语音的替代通道）
say "--- Audiomanagement volumesettings ---"
if command -v curl >/dev/null 2>&1; then
  curl -s --max-time 3 "http://[::1]:49252/audiomanagement/volumesettings" 2>/dev/null | head -c 400 | tee -a "$OUT"; echo | tee -a "$OUT"
else
  say "curl 不可用"
fi

# 6. RSI 与遮阳帘节点
say "--- RSI ---"
RSI=/lge/app_ro/bin/rsi-send
[ -x "$RSI" ] && say "rsi-send OK" || say "rsi-send 缺失"
say "sunblind 节点名: window.sunblinds / window.sunblind，属性 roofBlindSlide，动作 car_sunblind_open/close"

if [ "$ACT" = "1" ] && [ -x "$RSI" ]; then
  say "--- 实测遮阳帘（关闭→关闭态，不动开合就不影响你） ---"
  "$RSI" /window/sunblinds car_sunblind_close 2>&1 | head -3 | tee -a "$OUT"
fi

# 7. 语音闸门：车辆状态/舒适功能（只看文件与属性，不改）
say "--- 语音闸门线索 ---"
for p in /tmp/*speech* /tmp/*asr*; do [ -e "$p" ] && say "hit $p"; done
dmesg 2>/dev/null | grep -iE "speech|asr" | tail -5 | tee -a "$OUT"

say "===== DONE，结果在 U 盘 LIGHTS.txt ====="
