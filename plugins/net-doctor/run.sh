#!/bin/sh
# ==========================================================
# IDBOSS ID4 联网体检（只读）
#   一次拍清车机联网栈：网卡/路由/DNS、iptables 各表、
#   ANDROID_ISOLATION_* 链、nft、白名单候选文件、
#   23002/23003 监听、常用域名连通性。
#   不改任何规则，只在 state 下生成证据包。
# ==========================================================
OUTROOT=${IDBOSS_NET_DOCTOR_DIR:-/data/idboss/state/net-doctor}
TS=$(date +%Y%m%d-%H%M%S)
D=$OUTROOT/$TS
mkdir -p "$D" 2>/dev/null || { echo "建目录失败：$D"; exit 1; }

HOST=$(hostname 2>/dev/null || echo unknown)

echo "联网体检开始：$TS"

# ---------- 0 系统底子 ----------
{
  echo "host=$HOST  time=$TS"
  uname -a 2>&1
  echo
  uptime 2>&1
  echo
  date 2>&1
} > "$D/00-system.txt" 2>&1

# ---------- 1 网卡 / 路由 / DNS ----------
{
  echo "=== ip addr ==="; ip addr 2>&1
  echo; echo "=== ip route ==="; ip route 2>&1
  echo; echo "=== ip rule ==="; ip rule 2>&1
} > "$D/10-net-if.txt" 2>&1

{
  echo "=== /etc/resolv.conf ==="; cat /etc/resolv.conf 2>&1
  echo; echo "=== /etc/hosts ==="; cat /etc/hosts 2>&1
  echo; echo "=== /etc/nsswitch.conf ==="; cat /etc/nsswitch.conf 2>&1
} > "$D/11-dns-config.txt" 2>&1

# ---------- 2 iptables ----------
IPT=/usr/sbin/iptables
[ -x "$IPT" ] || IPT=iptables
{
  echo "=== iptables -S ==="; $IPT -S 2>&1
  echo; echo "=== iptables -nL -v ==="; $IPT -nL -v 2>&1
} > "$D/20-iptables-filter.txt" 2>&1

{
  echo "=== nat -S ==="; $IPT -t nat -S 2>&1
  echo; echo "=== mangle -S ==="; $IPT -t mangle -S 2>&1
} > "$D/21-iptables-nat-mangle.txt" 2>&1

{
  echo "=== ANDROID_ISOLATION 相关规则 ==="
  $IPT -S 2>/dev/null | grep -i 'ANDROID_ISOLATION' || echo "（没找到 ANDROID_ISOLATION_* 链）"
  echo
  for c in ANDROID_ISOLATION_OUT_FILTER ANDROID_ISOLATION_IN_FILTER; do
    echo "--- $c ---"
    $IPT -nL "$c" -v 2>&1 | head -60
    echo
  done
} > "$D/22-android-isolation.txt" 2>&1

# ---------- 3 nft（如果有） ----------
if command -v nft >/dev/null 2>&1; then
  nft list ruleset > "$D/23-nft.txt" 2>&1
else
  echo "（本机没有 nft）" > "$D/23-nft.txt"
fi

# ---------- 4 白名单候选文件（只列路径和大小，不打印内容） ----------
{
  echo "=== 名字里带 white / allow / netpol / firewall 的文件 ==="
  for base in /etc /data /lge /vw /oem /system /usr/local; do
    [ -d "$base" ] || continue
    find "$base" -maxdepth 4 \( -iname '*white*' -o -iname '*allowlist*' -o -iname '*netpol*' -o -iname '*firewall*' \) 2>/dev/null | head -80
  done
  echo
  echo "=== 可能相关的小配置文件（路径+大小） ==="
  for f in /etc/hosts /etc/resolv.conf /data/lge/wlan/hook.sh /data/idboss/hook.log; do
    [ -e "$f" ] && ls -l "$f" 2>&1
  done
} > "$D/24-whitelist-files.txt" 2>&1

# ---------- 5 监听端口 ----------
{
  echo "=== 关键端口 ==="
  netstat -tlnp 2>/dev/null | grep -E '23002|23003|8090|8091|22' || echo "（netstat 无匹配）"
  echo
  echo "=== 全部监听 ==="
  netstat -tlnp 2>&1 | head -80
} > "$D/30-listen.txt" 2>&1

# ---------- 6 连通性（只读探测） ----------
{
  echo "=== DNS 解析 ==="
  for h in www.baidu.com raw.githubusercontent.com; do
    echo "--- $h ---"
    nslookup "$h" 2>&1 | head -8
  done
  echo
  echo "=== TCP/HTTP 探测（curl -m 4） ==="
  for u in https://www.baidu.com https://raw.githubusercontent.com http://10.173.189.1:8091; do
    code=$(curl -m 4 -s -o /dev/null -w '%{http_code} %{time_total}' "$u" 2>/dev/null)
    echo "$u -> ${code:-失败}"
  done
  echo
  echo "=== ping 网关/DNS ==="
  ping -c 1 -W 2 223.5.5.5 2>&1 | tail -3
} > "$D/40-connect.txt" 2>&1

# ---------- 7 汇总 ----------
{
  echo "联网体检汇总  $TS"
  echo "iptables 规则条数：$(grep -c '^-A' "$D/20-iptables-filter.txt" 2>/dev/null)"
  echo "ANDROID_ISOLATION 命中：$(grep -c 'ANDROID_ISOLATION' "$D/22-android-isolation.txt" 2>/dev/null)"
  echo "白名单候选条目：$(grep -c '^/' "$D/24-whitelist-files.txt" 2>/dev/null)"
  echo "23002/23003 监听：$(grep -c -E '23002|23003' "$D/30-listen.txt" 2>/dev/null)"
  echo
  echo "连通性结果："
  sed -n '/TCP\/HTTP/,$p' "$D/40-connect.txt" | head -8
} > "$D/report.txt" 2>&1

# 打包，方便一键回传
( cd "$OUTROOT" && tar -czf "$TS.tar.gz" "$TS" 2>/dev/null )
echo
cat "$D/report.txt"
echo
echo "证据包：$OUTROOT/$TS.tar.gz"
exit 0
