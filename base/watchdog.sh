#!/bin/sh
# ==========================================================
# IDBOSS 看门狗 watchdog.sh
#   每 60 秒自检一次：22 / 8090 / 4445 / 防火墙 / 开机钩子
#   缺什么补什么，不重启原厂任何东西
#   由 hook.sh 拉起；自身单实例，重复启动直接退出
# ==========================================================
SELF=/data/idboss/watchdog.sh
PIDF=/data/idboss/state/watchdog.pid
LOG=/data/idboss/watchdog.log
mkdir -p /data/idboss/state 2>/dev/null

say() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >>"$LOG" 2>/dev/null; }

# 已经在跑就不再起第二份
if [ -f "$PIDF" ]; then
  old=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$old" ] && kill -0 "$old" 2>/dev/null; then
    exit 0
  fi
fi
echo $$ > "$PIDF"

[ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -gt 131072 ] && mv -f "$LOG" "$LOG.1"
say "看门狗启动 pid=$$ uid=$(id -u)"

n=0
while :; do
  n=$((n + 1))

  # ---- 1. SSH 22 ----
  if ! netstat -ltn 2>/dev/null | grep -q ':22 '; then
    say "22 不在，拉 sshd"
    systemctl reset-failed id6x-sshd.service 2>/dev/null
    systemd-run --no-block --unit=id6x-sshd.service \
      --property=Restart=always --property=RestartSec=5s --property=KillMode=process \
      /bin/sh /data/lge/ssh/serve.sh >/dev/null 2>&1
    # systemd 也不可用时，直接裸起
    sleep 3
    netstat -ltn 2>/dev/null | grep -q ':22 ' || \
      nohup /bin/sh /data/lge/ssh/serve.sh >/dev/null 2>&1 &
  fi

  # ---- 2. 框架 8090 ----
  if ! netstat -ltn 2>/dev/null | grep -q ':8090 '; then
    say "8090 不在，拉 idboss core"
    systemctl reset-failed idboss-core.service 2>/dev/null
    systemd-run --no-block --unit=idboss-core.service \
      --property=Restart=always --property=RestartSec=10s --property=KillMode=process \
      /bin/sh /data/idboss/idboss.sh >/dev/null 2>&1
    sleep 5
    netstat -ltn 2>/dev/null | grep -q ':8090 ' || \
      nohup /bin/sh /data/idboss/idboss.sh >/dev/null 2>&1 &
  fi

  # ---- 3. 兜底 shell 4445 ----
  if [ -x /usr/bin/socat ] && [ -f /data/idboss/fb.sh ]; then
    if ! /bin/ps 2>/dev/null | grep -q '[s]ocat TCP-LISTEN:4445'; then
      say "4445 不在，补"
      nohup /usr/bin/socat TCP-LISTEN:4445,reuseaddr,fork EXEC:/data/idboss/fb.sh,pty,stderr >/dev/null 2>&1 &
    fi
  fi

  # ---- 4. 防火墙放行（重启后 iptables 会被清） ----
  for pt in 22 8090 8091 4445; do
    /usr/sbin/iptables -C INPUT -p tcp --dport $pt -j ACCEPT 2>/dev/null || \
      /usr/sbin/iptables -I INPUT -p tcp --dport $pt -j ACCEPT 2>/dev/null
  done

  # ---- 4.5 商店快守护（5 秒级） ----
  if ! /bin/ps 2>/dev/null | grep -q "[s]tore_guard.sh"; then
    nohup /bin/sh /data/idboss/store_guard.sh >/dev/null 2>&1 &
    say "store_guard 不在，已拉起"
  fi

  # ---- 4.6 HUD 看守守护（5 秒级） ----
  if ! /bin/ps 2>/dev/null | grep -q "[h]ud_guard.sh"; then
    nohup /bin/sh /data/idboss/hud_guard.sh >/dev/null 2>&1 &
    say "hud_guard 不在，已拉起"
  fi

  # ---- 5. 开机钩子巡检（每 10 轮一次，省 IO） ----
  if [ $((n % 10)) -eq 1 ]; then
    for f in /lge/app_rw/wlan/wlan_startup.sh /lge/app_rw/bt/btapp_boot.sh; do
      [ -f "$f" ] || continue
      if ! grep -q 'data/idboss/hook.sh' "$f" 2>/dev/null; then
        say "钩子被覆盖：$f（等下次开机由 hook.sh 的 OTA 守卫插回）"
      fi
    done
  fi

  # ---- 6. 心跳（每 30 分钟记一条，证明还活着） ----
  if [ $((n % 30)) -eq 1 ]; then
    say "心跳 第${n}轮 22=$(netstat -ltn 2>/dev/null | grep -c ':22 ') 8090=$(netstat -ltn 2>/dev/null | grep -c ':8090 ') 8091=$(netstat -ltn 2>/dev/null | grep -c ':8091 ') 4445=$(/bin/ps 2>/dev/null | grep -c '[s]ocat TCP-LISTEN:4445')"
  fi

  sleep 60
done
