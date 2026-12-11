#!/bin/sh
# 车机侧：把 SSH 拉起来。root 控制台里只跑这一行。
#   sh /tmp/swdlusb/idboss/core/ssh_up.sh
LOGDIR=/data/idboss/logs
mkdir -p "$LOGDIR" 2>/dev/null || { LOGDIR=/tmp/idboss-logs; mkdir -p "$LOGDIR" 2>/dev/null; }
LOG="$LOGDIR/ssh_up.log"
say() { echo "$*"; { echo "$*" >> "$LOG"; } 2>/dev/null; }

say "== $(date '+%F %T')  身份: $(id 2>/dev/null)"

USB=""
for d in /tmp/swdlusb /media/sda1 /media/usb /run/media/sda1 /mnt/usb /tmp/usb; do
  [ -d "$d/idboss" ] && USB="$d/idboss" && break
done
say "USB=$USB"

if [ -n "$USB" ] && [ -f "$USB/operator.pub" ]; then
  for h in /home/root/.ssh /root/.ssh; do
    mkdir -p "$h" 2>/dev/null
    grep -q "agl-persist" "$h/authorized_keys" 2>/dev/null || cat "$USB/operator.pub" >> "$h/authorized_keys" 2>/dev/null
    chmod 700 "$h" 2>/dev/null
    chmod 600 "$h/authorized_keys" 2>/dev/null
  done
  say "公钥已放进 authorized_keys"
fi

SSHD=""
for b in /usr/sbin/sshd /usr/bin/sshd /sbin/sshd /bin/sshd; do
  [ -x "$b" ] && SSHD="$b" && break
done
say "sshd=$SSHD"

mkdir -p /run/sshd /var/run/sshd /var/empty 2>/dev/null
if [ ! -f /etc/ssh/ssh_host_ed25519_key ] && [ ! -f /etc/ssh/ssh_host_rsa_key ]; then
  if [ -x /usr/bin/ssh-keygen ]; then
    /usr/bin/ssh-keygen -A >> "$LOG" 2>/dev/null && say "主机密钥已生成"
  fi
fi

if [ -n "$SSHD" ]; then
  pkill -f "$SSHD" 2>/dev/null
  "$SSHD" -p 22 >> "$LOG" 2>/dev/null
  sleep 1
  if grep -q " 0016 " /proc/net/tcp /proc/net/tcp6 2>/dev/null; then
    say "22 端口在听，可以连了"
  else
    say "22 没起来，看 $LOG 里的报错"
  fi
else
  for b in /usr/sbin/dropbear /usr/bin/dropbear; do
    if [ -x "$b" ]; then
      "$b" -p 22 >> "$LOG" 2>/dev/null
      sleep 1
      say "没有 sshd，改用 dropbear 起了 22"
      break
    fi
  done
fi

say "22 监听情况: $(netstat -lnt 2>/dev/null | grep ':22' | head -3)"
say "做完把上面几行发我"