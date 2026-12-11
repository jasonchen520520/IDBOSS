#!/bin/sh
# IDBOSS 车机全量采集器 v1
# 一条命令把所有需要的证据一次抓完，只读，不改系统、不动任何配置。
#
# 用法（车机上）：
#   sh /tmp/swdlusb/idboss/collect/collect_car.sh
#   sh /tmp/swdlusb/idboss/collect/collect_car.sh --full     # 连带把大二进制一起打包
#
# 产物：
#   /data/idboss/collect/REPORT.txt       人能直接看的清单（末尾有「十二条结论」）
#   /data/idboss/collect/bundle.tar.gz    打包件，拉回电脑分析用
#   若 /tmp/swdlusb 存在，同时复制一份到 U 盘根目录

HOST=$(hostname 2>/dev/null || echo unknown)
OUT=/data/idboss/collect
mkdir -p "$OUT/files" "$OUT/logs" 2>/dev/null || { OUT=/tmp/collect_$$; mkdir -p "$OUT/files" "$OUT/logs"; }
REPORT="$OUT/REPORT.txt"
FULL=0
[ "${1:-}" = "--full" ] && FULL=1
: > "$REPORT" 2>/dev/null

sec() { echo "" >> "$REPORT"; echo "######## $* ########" >> "$REPORT"; }
ln_() { echo "$*" >> "$REPORT"; }
run() { echo "\$ $*" >> "$REPORT"; ( $* ) >> "$REPORT" 2>&1; echo "" >> "$REPORT"; }
cap() {  # cap 说明 路径
  [ -f "$2" ] || { ln_ "[缺] $2"; return 0; }
  cp -f "$2" "$OUT/files/$(echo "$2" | tr '/' '_')" 2>/dev/null && ln_ "[已取] $2 ($(wc -c < "$2" 2>/dev/null) 字节)" || ln_ "[失败] $2"
}
hashf() {  # 记录大文件大小与校验和，不复制
  [ -f "$1" ] || { ln_ "[缺] $1"; return 0; }
  sz=$(wc -c < "$1" 2>/dev/null); sz=${sz:-0}
  h=$(md5sum "$1" 2>/dev/null | awk '{print $1}')
  [ -z "$h" ] && h=$(busybox md5sum "$1" 2>/dev/null | awk '{print $1}')
  ln_ "[大件] $1 size=$sz md5=${h:-NA}"
  if [ "$FULL" = "1" ] && [ "$sz" -lt 400000000 ]; then
    cp -f "$1" "$OUT/files/$(echo "$1" | tr '/' '_')" 2>/dev/null && ln_ "  -> 已一并打包"
  fi
}
K=   # 结论累积
mark() { K="$K$*
"; }

ln_ "IDBOSS 全量采集  $(date)  host=$HOST  full=$FULL"
mark "采集时间 $(date)"

# ---------------- 1. 系统与硬件 ----------------
sec "1 系统硬件"
run uname -a
run cat /proc/version
run uptime
run cat /proc/cpuinfo
run cat /proc/meminfo
run df
run mount
run lsmod
run cat /proc/cmdline

# ---------------- 2. 网卡与监听 ----------------
sec "2 网络"
run ifconfig -a
run netstat -lntp
run netstat -lnup
run cat /etc/hosts
run cat /etc/resolv.conf

# ---------------- 3. 固件版本 ----------------
sec "3 固件版本"
for f in /lge/version* /lge/*version* /data/*version* /etc/version* /lge/hmi/version* /lge/app_ro/version*; do
  [ -f "$f" ] || continue
  ln_ "--- $f ---"; head -40 "$f" >> "$REPORT" 2>/dev/null
done
run ls -la /lge
run ls -la /lge/app_ro
run ls -la /data
run ls -la /data/lge
run ls -la /lge/hmi
FW=$(ls -1 /lge/hmi/*.jar 2>/dev/null | head -1)
mark "固件线索：$FW"

# ---------------- 4. HMI 进程与 JVM ----------------
sec "4 HMI / JVM"
run ps -ef
PID=$(ps -ef 2>/dev/null | grep -E "de\.vw\.mib\.MIBMain|bench\.platform" | grep -v grep | awk '{print $2}' | head -1)
ln_ "HMI_PID=${PID:-none}"
mark "HMI 进程：${PID:-none}"
if [ -n "${PID:-}" ]; then
  run cat "/proc/$PID/cmdline"
  run cat "/proc/$PID/maps"
  run cat "/proc/$PID/status"
fi
run /lge/hmi/jvm/bin/java -version
run ls -la /lge/hmi/jvm
run ls -la /lge/hmi/jvm/lib
run ls -la /lge/hmi/jvm/bin
for j in /lge/hmi/jvm/lib/*.jar /lge/hmi/*.jar /lge/hmi/*/*.jar; do [ -f "$j" ] && hashf "$j"; done

# ---------------- 5. 语音 ----------------
sec "5 语音引擎与闸门"
run ps -ef
run ls -la /lge/app_ro/bin
run ls -la /lge/app_ro/lib
for b in /lge/app_ro/bin/*speech* /lge/app_ro/bin/*asr* /lge/app_ro/bin/*vr* /lge/app_ro/bin/*sds* /lge/app_ro/lib/*speech* /lge/app_ro/lib/*asr*; do
  [ -e "$b" ] && hashf "$b"
done
run find /data /lge/app_rw -maxdepth 3 \( -iname "*speech*" -o -iname "*asr*" -o -iname "*featureflag*" -o -iname "*.cfg" -o -iname "*.json" \)
for c in /data/*speech* /data/*asr* /data/*feature* /lge/app_rw/*speech*; do [ -f "$c" ] && cap "" "$c"; done
SP=$(ps -ef 2>/dev/null | grep -iE "speech|asr|semvox|vr" | grep -v grep | wc -l)
mark "语音相关进程数：$SP"

# ---------------- 6. 导航 ----------------
sec "6 导航"
run ls -la /data/lge/navi
for n in /data/lge/navi/*; do [ -f "$n" ] && hashf "$n"; done
NAV=$(ls -S /data/lge/navi/ 2>/dev/null | head -1)
if [ -n "$NAV" ] && [ -f "/data/lge/navi/$NAV" ]; then
  ln_ "--- 导航主二进制 $NAV 关键字统计 ---"
  for k in trafficLight TrafficLight 红绿灯 Ampel timeToGreen signalPhase; do
    c=$(grep -ac "$k" "/data/lge/navi/$NAV" 2>/dev/null)
    ln_ "  $k = ${c:-0}"
  done
  # 抓一段红绿灯相关字符串，供比对用
  cat "/data/lge/navi/$NAV" 2>/dev/null | tr -c '[:print:]' '\n' | grep -iE "trafficlight|timeToGreen|ampel" | head -40 > "$OUT/files/navi_traffic_strings.txt" 2>/dev/null
  ln_ "红绿灯字符串样本行数=$(wc -l < "$OUT/files/navi_traffic_strings.txt" 2>/dev/null)"
  mark "导航红绿灯字符串样本：$(wc -l < "$OUT/files/navi_traffic_strings.txt" 2>/dev/null) 行"
fi
run readlink -f /data/lge/navi/navicore

# ---------------- 7. QNX 桥 / RSI ----------------
sec "7 QNX 与 RSI"
run ls -la /data/qnx-splash
run ls -la /data/qnx-splash/scripts
cap "" /data/qnx-splash/scripts/ivi-run.sh
RS=0
for r in /lge/app_ro/bin/rsi-send /lge/app_ro/bin/rsi-subscribe /lge/app_ro/bin/rsi-*; do
  [ -e "$r" ] || continue
  RS=1; ln_ "[有] $r"; ls -l "$r" >> "$REPORT" 2>/dev/null
done
mark "RSI 通道：$([ $RS = 1 ] && echo 有 || echo 无)"

# ---------------- 8. 自启钩子 ----------------
sec "8 自启钩子"
cap "" /lge/app_rw/wlan/wlan_startup.sh
cap "" /lge/app_rw/bt/btapp_boot.sh
run ls -la /lge/app_rw
run ls -la /lge/app_rw/wlan

# ---------------- 9. REST 通道 ----------------
sec "9 REST 通道实测"
CURL=""
command -v curl >/dev/null 2>&1 && CURL="curl -s --max-time 4"
[ -z "$CURL" ] && ln_ "curl 不可用，用 busybox wget"
probe() {
  ln_ "--- $1 ---"
  ln_ "GET $2"
  if [ -n "$CURL" ]; then $CURL "$2" 2>/dev/null | head -c 600 >> "$REPORT"
  else busybox wget -q -O - -T 4 "$2" 2>/dev/null | head -c 600 >> "$REPORT"; fi
  echo "" >> "$REPORT"
}
probe "服务清单"          "http://[::1]:80/"
probe "simplenavigation"  "http://[::1]:80/?name=simplenavigation"
probe "carstatus"         "http://[::1]:80/?name=carstatus"
probe "trafficlight"      "http://[::1]:80/?name=online.trafficlight"
probe "audiomanagement52" "http://[::1]:49252/audiomanagement/volumesettings"
probe "audiomanagement53" "http://[::1]:49253/audiomanagement/"
probe "keyStates"         "http://[::1]:49611/input/keyStates/"
probe "smartlight"        "http://[fd53:7cb8:383:3::73]:49520/smartlight/"

# ---------------- 10. 已装插件与日志 ----------------
sec "10 已装插件与日志"
run ls -la /data/idboss
run find /data/idboss -maxdepth 3 -type f
cap "" /data/bench-console.log
for l in /tmp/*.log /data/*.log /lge/app_rw/*.log; do [ -f "$l" ] && cap "" "$l"; done
run dmesg

# ---------------- 10.5 代理上线取证（360 / 语音键 / 左竖栏） ----------------
sec "10.5 代理上线取证"
CURL=""
command -v curl >/dev/null 2>&1 && CURL="curl -s --max-time 5"
port_l() { grep -q " 0$1 " /proc/net/tcp /proc/net/tcp6 2>/dev/null; }
g2() {  # g2 标题 地址
  ln_ "--- $1 ---"
  if [ -n "$CURL" ]; then $CURL "$2" 2>/dev/null | head -c 2000 >> "$REPORT"
  else busybox wget -q -O - -T 5 "$2" 2>/dev/null | head -c 2000 >> "$REPORT"; fi
  echo "" >> "$REPORT"
}

# 10.5.1 代理控制口
if [ -n "$CURL" ] && [ -n "$($CURL http://127.0.0.1:8097/ping 2>/dev/null)" ]; then
  mark "代理 8097：在跑"
  g2 "ping"   "http://127.0.0.1:8097/ping"
  g2 "status" "http://127.0.0.1:8097/status"
  for v in FRONT REAR SIDEBOTH NONE; do
    g2 "cam360 $v" "http://127.0.0.1:8097/cam360?view=$v"
    sleep 1
  done
  g2 "sidebar恢复" "http://127.0.0.1:8097/sidebar?hide=0"
  g2 "音量读" "http://127.0.0.1:8097/volume?delta=0"
  g2 "HUD类与方法(全量)" "http://127.0.0.1:8097/probe?q=hud&all=1&max=40"
  g2 "HUD可写文本方法"   "http://127.0.0.1:8097/probe?q=hud&max=40"
else
  mark "代理 8097：没跑（先执行 sh /tmp/swdlusb/idboss/agent/start-agent.sh）"
fi

# 10.5.2 语音键真名：全量按键表，不截断
if [ -n "$CURL" ]; then $CURL "http://[::1]:49611/input/keyStates/" > "$OUT/files/keyStates_full.json" 2>/dev/null; fi
KSZ=$(wc -c < "$OUT/files/keyStates_full.json" 2>/dev/null); KSZ=${KSZ:-0}
ln_ "keyStates 全量=$KSZ 字节"
if [ "$KSZ" -gt 0 ]; then
  KV=$(grep -oiE "voice|speech|ptt|mic" "$OUT/files/keyStates_full.json" 2>/dev/null | wc -l)
  mark "keyStates 全量 $KSZ 字节，voice/speech 命中 $KV 处"
  grep -oiE '"[a-zA-Z]*(voice|speech|ptt|mic)[a-zA-Z]*"' "$OUT/files/keyStates_full.json" 2>/dev/null | sort -u | head -30 >> "$REPORT"
fi

# 10.5.3 语音激活服务状态
g2 "speechactivation" "http://[::1]:80/?name=speechactivation"
g2 "speechgeneral"    "http://[::1]:80/?name=speechgeneral"
SP2=$(ps -ef 2>/dev/null | grep -iE "speechactivation|semvox|nuance|sds" | grep -v grep | wc -l)
mark "语音激活进程数：$SP2"

# ---------------- 10.6 红绿灯数据源取证（抓包 + 导航二进制） ----------------
sec "10.6 红绿灯数据源取证"

# (1) 导航主二进制：先看是不是 UPX 壳，再抠红绿灯相关字符串
NAVBIN=/data/lge/navi/navicore
if [ -f "$NAVBIN" ]; then
  sz=$(wc -c < "$NAVBIN" 2>/dev/null); sz=${sz:-0}
  head16=$(dd if="$NAVBIN" bs=16 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')
  ln_ "navicore size=$sz head16=$head16"
  echo "$head16" | grep -qi '55505821' && ln_ "检测到 UPX 壳（55505821=UPX!）"
  # 抠字符串（只读，不写回）
  dd if="$NAVBIN" bs=1M count=40 2>/dev/null | tr -c '[:print:]' '\n' \
    | grep -iE "trafficlight|traffic_light|redlight|greenlight|countdown|timeToGreen|signalphase|intersection" \
    | sort -u > "$OUT/files/navi_light_strings.txt" 2>/dev/null
  NL=$(wc -l < "$OUT/files/navi_light_strings.txt" 2>/dev/null); NL=${NL:-0}
  ln_ "红绿灯相关字符串 $NL 行（见 files/navi_light_strings.txt）"
  mark "导航二进制红绿灯字符串：$NL 行"
  # 顺手看有没有"倒计时数字"风格的短字符串
  dd if="$NAVBIN" bs=1M count=40 2>/dev/null | tr -c '[:print:]' '\n' \
    | grep -iE "^(light|ampel|signal)[a-z_]*$" | sort -u | head -20 >> "$REPORT" 2>/dev/null
else
  ln_ "[缺] $NAVBIN"
  mark "导航二进制：没找到 /data/lge/navi/navicore"
fi

# (2) 车机侧抓包：看导航云端响应里到底有没有红绿灯字段。没有 tcpdump 就跳过
if command -v tcpdump >/dev/null 2>&1; then
  ln_ "tcpdump 在位：抓 60 秒非 22 端口流量到 /tmp/navcap.pcap（只抓不传）"
  timeout 60 tcpdump -i any -s 0 -w /tmp/navcap.pcap 'not port 22 and not port 8097' >/dev/null 2>&1
  if [ -f /tmp/navcap.pcap ]; then
    cp -f /tmp/navcap.pcap "$OUT/files/navcap.pcap" 2>/dev/null
    CS=$(wc -c < /tmp/navcap.pcap 2>/dev/null); CS=${CS:-0}
    ln_ "抓包大小 $CS 字节"
    tr -c '[:print:]' '\n' < /tmp/navcap.pcap 2>/dev/null \
      | grep -iE "trafficlight|redlight|greenlight|countdown|amap|autonavi|mxn" | sort -u | head -30 >> "$REPORT" 2>/dev/null
    TLS=$(tr -c '[:print:]' '\n' < /tmp/navcap.pcap 2>/dev/null | grep -c "TLS")
    ln_ "TLS 记录数 $TLS（大于 0 说明流量已加密，字段读不出，只能看域名）"
    mark "抓包 $CS 字节，TLS 记录 $TLS（>0 则字段不可读）"
  else
    ln_ "抓包失败（无权限或无流量）"
  fi
else
  ln_ "车机没有 tcpdump，抓包这条路跳过"
  mark "抓包：车机无 tcpdump"
fi

# (3) 原厂导航有没有把红绿灯喂给界面：看日志痕迹 + 导航服务输出
LOGHIT=0
for l in /data/*.log /lge/app_rw/*.log /tmp/*.log /data/idboss/agent.log; do
  [ -f "$l" ] || continue
  c=$(grep -aic "trafficlight\|traffic light" "$l" 2>/dev/null); c=${c:-0}
  [ "$c" -gt 0 ] && {
    ln_ "日志命中 $l = $c 处"
    LOGHIT=$((LOGHIT+c))
    grep -ai "trafficlight" "$l" 2>/dev/null | tail -5 >> "$REPORT"
  }
done
mark "日志里红绿灯痕迹：$LOGHIT 处"

if [ -n "$CURL" ]; then
  $CURL "http://[::1]:80/?name=simplenavigation" > "$OUT/files/navi_service.json" 2>/dev/null
  NSZ=$(wc -c < "$OUT/files/navi_service.json" 2>/dev/null); NSZ=${NSZ:-0}
  NLIGHT=$(grep -oiE "light|signal|countdown" "$OUT/files/navi_service.json" 2>/dev/null | wc -l)
  ln_ "导航服务输出 $NSZ 字节，light/signal/countdown 命中 $NLIGHT 处"
  mark "导航服务里灯相关字段：$NLIGHT 处（0 = 界面拿不到灯数据）"
fi

# (4) HUD 侧：有没有媒体/文本槽的痕迹（判断歌词能不能上 HUD）
HUDBIN=0
for l in /data/*.log /lge/app_rw/*.log /tmp/*.log; do
  [ -f "$l" ] || continue
  c=$(grep -aic "hud" "$l" 2>/dev/null); c=${c:-0}
  HUDBIN=$((HUDBIN+c))
done
ln_ "日志里 hud 字样命中 $HUDBIN 处"
HUDTXT=$(grep -aic "hud.*lyric\|hud.*title\|hud.*artist" /data/*.log /lge/app_rw/*.log 2>/dev/null | awk -F: '{s+=$2} END {print s+0}')
mark "HUD 日志痕迹 $HUDBIN 处；HUD 歌词/媒体痕迹 ${HUDTXT:-0} 处（0 = HUD 不接媒体文本）"

# ---------------- 11. 十二条结论 ----------------
sec "11 结论速览"
echo "$K" >> "$REPORT"

# ---------------- 12. 打包 ----------------
sec "12 打包"
BUNDLE="$OUT/bundle.tar.gz"
rm -f "$BUNDLE"
( cd "$OUT" && tar czf "$BUNDLE" REPORT.txt files logs 2>/dev/null )
BSZ=$(wc -c < "$BUNDLE" 2>/dev/null); BSZ=${BSZ:-0}
ln_ "bundle=$BSZ 字节"
ln_ "文件数=$(ls -1 "$OUT/files" 2>/dev/null | wc -l)"

if [ -d /tmp/swdlusb ]; then
  cp -f "$BUNDLE" /tmp/swdlusb/COLLECT_bundle.tar.gz 2>/dev/null && ln_ "已复制到 U 盘 COLLECT_bundle.tar.gz"
  cp -f "$REPORT" /tmp/swdlusb/COLLECT_REPORT.txt 2>/dev/null && ln_ "已复制到 U 盘 COLLECT_REPORT.txt"
fi

echo "===== 采集完成 ====="
echo "清单：$REPORT"
echo "打包：$BUNDLE（$BSZ 字节，文件 $(ls -1 "$OUT/files" 2>/dev/null | wc -l) 个）"
echo "===== 结论速览 ====="
echo "$K"
