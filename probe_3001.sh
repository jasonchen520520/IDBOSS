#!/bin/sh
# IDBOSS 通道探测（只读，不改任何东西）
# 车机 root 控制台执行： sh /tmp/swdlusb/idboss/probe_3001.sh
# 结果写到同目录 PROBE.txt（U 盘），同时屏幕回显
set -u
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
BASE=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd) || exit 1
OUT="$BASE/PROBE.txt"
: > "$OUT" 2>/dev/null || OUT=/tmp/PROBE.txt
say() { printf '%s\n' "$*" >> "$OUT" 2>/dev/null; printf '%s\n' "$*"; }

say "===== IDBOSS 通道探测 ====="
say "时间: $(date '+%Y-%m-%d %H:%M:%S')"
say "机型: $(hostname 2>/dev/null) / $(uname -m 2>/dev/null) / 内核 $(uname -r 2>/dev/null)"
VER=""
for f in /lge/app_ro/etc/*version* /lge/app_ro/version* /etc/version; do
  [ -f "$f" ] && VER="$VER [$(basename "$f")] $(head -c 120 "$f" 2>/dev/null | tr '\n' ' ')"
done
[ -n "$VER" ] && say "版本线索:$VER"
say ""

say "===== 1. 原厂命令行 ====="
for t in /lge/app_ro/bin/rsi-send /lge/app_ro/bin/rsi-subscribe /lge/app_ro/bin/rsi-listen; do
  if [ -x "$t" ]; then say "有: $t"; else say "无: $t"; fi
done
for c in tcpdump flock socat curl wget; do
  p=$(command -v "$c" 2>/dev/null || :)
  if [ -n "$p" ]; then say "有: $c -> $p"; else say "无: $c"; fi
done
for c in java python python3; do
  p=$(command -v "$c" 2>/dev/null || :)
  if [ -n "$p" ]; then say "有: $c -> $p"; else say "无: $c"; fi
done
say ""

say "===== 2. HMI JVM（Attach 能力） ====="
if [ -x /lge/hmi/jvm/bin/java ]; then say "有: /lge/hmi/jvm/bin/java"; else say "无: /lge/hmi/jvm/bin/java"; fi
if [ -r /lge/hmi/jvm/lib/tools.jar ]; then say "有: tools.jar（能 Attach）"; else say "无: tools.jar（不能 Attach）"; fi
HPID=""
for p in /proc/[0-9]*; do
  id=${p##*/}
  [ -r "$p/cmdline" ] || continue
  if tr '\000' '\n' < "$p/cmdline" 2>/dev/null | grep -Eqx 'de\.vw\.mib\.MIBMain|bench\.platform\.BenchPlatform'; then
    HPID=$id
  fi
done
if [ -n "$HPID" ]; then
  say "HMI 进程: pid=$HPID"
  say "  cmdline: $(tr '\000' ' ' < "/proc/$HPID/cmdline" 2>/dev/null | cut -c1-200)"
else
  say "HMI 进程: 没找到"
fi
say ""

say "===== 3. 本机 REST 接口 ====="
probe() { # probe 名字 URL
  code=000
  if command -v curl >/dev/null 2>&1; then
    code=$(curl -s -o /tmp/.pr.$$ -w '%{http_code}' --max-time 3 "$2" 2>/dev/null || echo 000)
  fi
  if [ "$code" = "200" ] || [ "$code" = "201" ]; then
    n=$(wc -c < /tmp/.pr.$$ 2>/dev/null || echo 0)
    say "通: $1  ($2) code=$code, ${n}B"
    head -c 150 /tmp/.pr.$$ 2>/dev/null | tr -d '\r\n' | cut -c1-150 | sed 's/^/    样例: /'
    printf '\n' >> "$OUT"
  else
    say "不通: $1  ($2) code=$code"
  fi
  rm -f /tmp/.pr.$$
}
probe "按键状态"     "http://[::1]:49611/input/keyStates/"
probe "电话"         "http://[::1]:49611/phone/calls/"
probe "投屏"         "http://[::1]:49611/smartphoneintegration/calls/"
probe "音频管理"     "http://[::1]:49253/audiomanagement/"
probe "导航注册中心" "http://[::1]:80/?name=simplenavigation"
probe "语音助手归属" "http://[::1]:49611/speechactivationcontroller/"
probe "灯带"         "http://[fd53:7cb8:383:3::73]:49520/smartlight/"
say ""

say "===== 4. 关键文件 ====="
for f in /data/qnx-splash/scripts/ivi-run.sh /data/lge/navi/navicore /data/lge/wlan/wlan_startup.sh /data/lge/ssh/hook.sh /data/plugins/pluginctl.sh; do
  if [ -L "$f" ]; then say "有(链接): $f -> $(readlink "$f" 2>/dev/null)"
  elif [ -e "$f" ]; then say "有: $f"; else say "无: $f"; fi
done
say ""

say "===== 5. 网络 ====="
if command -v ip >/dev/null 2>&1; then
  ip -o link 2>/dev/null | awk '{print "网卡: "$2}' >> "$OUT" 2>/dev/null
  ip -o link 2>/dev/null | awk '{print "网卡: "$2}'
else
  say "无 ip 命令"
fi
if command -v tcpdump >/dev/null 2>&1; then
  say "tcpdump 在（CarLife 抓包触发方式可用）"
else
  say "tcpdump 不在（CarLife 抓包触发方式不可用，只剩 RSI 方式）"
fi
say ""

say "===== 6. 对应关系（照结果看） ====="
say "rsi-send 有      -> OK里程重置、CarLife自动连接(RSI)、仪表读写 有戏"
say "tools.jar 有     -> 全屏/藏左栏/加菜单/商店进车机 全能做"
say ":49611 通        -> 按键增强、语音归属(speechactivationcontroller) 可查"
say ":49253 通        -> 声浪、语音播报 可做"
say ":80 导航通       -> 能拿导航机动数据（SmartLight 类功能）"
say ""
say "结果文件: $OUT"
sync 2>/dev/null || :
