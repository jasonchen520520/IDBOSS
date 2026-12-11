#!/bin/sh
# ==========================================================
# addkey.sh —— 把你自己的 SSH 公钥装进车机
#
# 为什么要它：install 内置的公钥是作者的，车友手里没有对应私钥，
#             拿别人装好的车机永远登不上去。你自己的公钥得自己装。
#
# 用法（控制台）：
#   1 把你电脑上的 id_ed25519.pub（或 id_rsa.pub）拷到 U 盘根目录
#   2 车机插 U 盘，root 控制台执行：sh /tmp/swdlusb/addkey.sh
#   3 敲 reboot，然后用你电脑的私钥连 ssh root@10.173.189.1
#
# 也接受 U 盘根目录放 authorized_keys（多行公钥）
# ==========================================================

SRC=$(dirname "$0")
[ -d "$SRC/idboss" ] && [ -f "$SRC/idboss/core/idboss.sh" ] && SRC="$SRC/idboss/core"
AK=/data/lge/ssh/authorized_keys

if [ "$(id -u)" != "0" ]; then
  echo "需要 root"
  exit 1
fi
mkdir -p /data/lge/ssh /var/run/sshd
[ -f "$AK" ] || : >"$AK"

n=0
for f in "$SRC/id_ed25519.pub" "$SRC/id_rsa.pub" "$SRC/mykey.pub" "$SRC/authorized_keys"; do
  [ -f "$f" ] || continue
  while IFS= read -r line; do
    case "$line" in
      ssh-*|ecdsa-*|sk-ssh-*) ;;
      *) continue ;;
    esac
    key=$(echo "$line" | awk '{print $2}')
    [ -n "$key" ] || continue
    if grep -qF "$key" "$AK" 2>/dev/null; then
      echo "已存在，跳过: $(echo "$line" | awk '{print $NF}')"
    else
      echo "$line" >>"$AK"
      echo "已添加: $(echo "$line" | awk '{print $NF}')"
      n=$((n + 1))
    fi
  done <"$f"
done
chmod 600 "$AK" 2>/dev/null
chown 0:0 "$AK" 2>/dev/null

if [ "$n" = "0" ]; then
  echo "没添加任何公钥。检查 U 盘根目录有没有 id_ed25519.pub / id_rsa.pub"
else
  echo "共添加 $n 条，当前 authorized_keys 条数: $(grep -c 'ssh-' "$AK" 2>/dev/null)"
  echo "下一步：reboot，然后用你的私钥 ssh root@10.173.189.1"
fi
