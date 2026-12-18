#!/bin/sh
# ==========================================================
# 全车侦察 recon：一次跑完，产出一个可回传的证据包
#   谁在监听 / 谁在画 / 谁打开了什么设备 / VIWI 全树 / 原厂钩子
#   结果：/data/idboss/state/recon/<时间戳>/  + 同名 .tar.gz
# ==========================================================
OUTROOT=/data/idboss/state/recon
TS=$(date +%Y%m%d-%H%M%S)
D=$OUTROOT/$TS
mkdir -p "$D" 2>/dev/null || { echo "建目录失败 $D"; exit 1; }
SELF=$(dirname "$0")
TMP=${PLUGIN_TMP_DIR:-/tmp/recon}
mkdir -p "$TMP" 2>/dev/null || true
printf 'READY\n' > "$TMP/ready" 2>/dev/null || true

log() { echo "$*" >> "$D/report.txt"; }

log "=========================================="
log "全车侦察  $TS"
log "uid=$(id -u)  host=$(hostname 2>/dev/null)  uptime=$(uptime 2>/dev/null)"
log "=========================================="

# ---- 0 系统底子 ----
{
  uname -a
  echo
  cat /proc/version 2>/dev/null
  echo
  cat /proc/cmdline 2>/dev/null
  echo
  date
  echo
  mount | head -40
} > "$D/00-system.txt" 2>&1

# ---- 1 谁在监听 ----
netstat -tlnp > "$D/10-listen.txt" 2>&1
{ ss -tlnp 2>/dev/null || true; } > "$D/11-ss-listen.txt" 2>&1
{ ss -tnp 2>/dev/null || true; } > "$D/12-ss-conn.txt" 2>&1
log "监听端口数：$(grep -c LISTEN "$D/10-listen.txt" 2>/dev/null)"

# ---- 2 进程全表 ----
ps > "$D/20-ps.txt" 2>&1
ps aux 2>/dev/null > "$D/21-psaux.txt" 2>&1

# ---- 3 每个监听进程：命令行 + 打开的文件描述符（"谁读谁发"的铁证）----
PIDS=$(awk '{print $NF}' "$D/10-listen.txt" 2>/dev/null | grep '/' | cut -d/ -f1 | sort -u)
echo "监听进程数：$(echo "$PIDS" | grep -c .)" >> "$D/report.txt"
for p in $PIDS; do
  [ -d "/proc/$p" ] || continue
  {
    echo "=== pid=$p ==="
    echo -n "cmdline: "; tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null; echo
    echo "fd:"
    ls -l "/proc/$p/fd" 2>/dev/null
    echo "maps(显示相关):"
    grep -E 'lvds|/dev/fb|/dev/dri|shm|graphic' "/proc/$p/maps" 2>/dev/null | head -20
    echo
  } >> "$D/30-fd.txt" 2>&1
done

# ---- 4 帧节点：共享内存 / 显示设备 ----
{
  echo "=== /dev/shm ==="; ls -la /dev/shm 2>&1
  echo "=== /dev/dri ==="; ls -la /dev/dri 2>&1
  echo "=== /dev/fb* ==="; ls -la /dev/fb* 2>&1
  echo "=== /dev/graphics ==="; ls -la /dev/graphics 2>&1
  echo "=== /tmp 里的大文件 ==="; ls -laS /tmp 2>&1 | head -20
} > "$D/40-frames.txt" 2>&1

# 谁把这些设备映射进了自己的地址空间
grep -l -E 'lvds|fb0|/dev/dri|/dev/shm' /proc/*/maps 2>/dev/null > "$D/41-who-maps.txt" 2>&1

# ---- 5 每个本机端口试一下，看谁吐 JSON ----
PORTS=$(grep LISTEN "$D/10-listen.txt" 2>/dev/null | awk '{print $4}' | grep -oE '[0-9]+$' | sort -u)
echo "=== 端口试探（看哪个回 JSON）===" > "$D/50-port-probe.txt"
for pt in $PORTS; do
  body=$(curl -s -m 2 "http://127.0.0.1:$pt/" 2>/dev/null | head -c 300)
  [ -n "$body" ] && {
    echo "### port=$pt" >> "$D/50-port-probe.txt"
    echo "$body" >> "$D/50-port-probe.txt"
    echo >> "$D/50-port-probe.txt"
  }
done

# ---- 6 VIWI 全树 ----
if [ -x /usr/bin/python ]; then
  /usr/bin/python "$SELF/recon.py" "http://127.0.0.1:80" "$D/60-viwi-80" 240 >> "$D/report.txt" 2>&1
  /usr/bin/python "$SELF/recon.py" "http://127.0.0.1:49520" "$D/61-viwi-49520" 120 >> "$D/report.txt" 2>&1
else
  log "没有 python，VIWI 树跳过（先看 50-port-probe.txt）"
fi

# ---- 7 原厂钩子与可写分区 ----
{
  echo "=== /vw ==="; ls -la /vw 2>&1
  echo "=== /vw/hmiroot.sh ==="; cat /vw/hmiroot.sh 2>&1 | head -40
  echo "=== /lge/app_rw ==="; ls -la /lge/app_rw 2>&1
  echo "=== /lge/app_rw/wlan ==="; ls -la /lge/app_rw/wlan 2>&1
  echo "=== /lge/app_rw/bt ==="; ls -la /lge/app_rw/bt 2>&1
  echo "=== 可写测试 ==="
  for m in /data /vw /lge/app_rw /home; do
    if touch "$m/.rwtest" 2>/dev/null; then echo "$m 可写"; rm -f "$m/.rwtest"; else echo "$m 不可写"; fi
  done
} > "$D/70-hooks.txt" 2>&1

# ---- 8 原厂在跑什么服务 ----
systemctl list-units --type=service --state=running > "$D/80-services.txt" 2>&1
crontab -l > "$D/81-crontab.txt" 2>&1

# ---- 9 防火墙现状 ----
{ /usr/sbin/iptables -S 2>&1 | head -80; } > "$D/90-iptables.txt" 2>&1

# ---- 打包 ----
cd "$OUTROOT" && tar czf "$TS.tar.gz" "$TS" 2>/dev/null
log ""
log "采集完成：$D"
log "回传包：$OUTROOT/$TS.tar.gz  $(wc -c < "$OUTROOT/$TS.tar.gz" 2>/dev/null) 字节"
log "证据包各部分：10 端口 / 30 文件描述符 / 40 帧节点 / 50 端口试探 / 60 VIWI树 / 70 钩子 / 80 服务"

echo "完成：$D"
echo "回传包：$OUTROOT/$TS.tar.gz"
