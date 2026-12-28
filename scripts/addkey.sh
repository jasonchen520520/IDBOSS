#!/bin/sh
# ============================================================
# addkey.sh —— 把 U 盘根目录的 SSH 公钥加进车机授权列表
# 用法：sh /tmp/swdlusb/addkey.sh
# 前提：U 盘根目录放了你自己的 id_ed25519.pub（其它 *.pub 也行）
# ============================================================
SRC=$(dirname "$0")
PUB=""
for f in "$SRC/id_ed25519.pub" "$SRC"/*.pub; do
  [ -f "$f" ] && PUB="$f" && break
done
if [ -z "$PUB" ]; then
  echo "!! 没找到公钥文件：把笔记本生成的 id_ed25519.pub 放到 U 盘根目录再跑"
  exit 1
fi
AK=/data/lge/ssh/authorized_keys
mkdir -p /data/lge/ssh || { echo "!! 没法创建 /data/lge/ssh"; exit 1; }
touch "$AK" || { echo "!! 没法写 $AK"; exit 1; }
ADDED=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  name=${line##* }
  if grep -Fq "$line" "$AK" 2>/dev/null; then
    echo "已存在：$name"
  else
    printf '%s\n' "$line" >> "$AK"
    echo "已添加：$name"
    ADDED=$((ADDED + 1))
  fi
done < "$PUB"
chmod 600 "$AK" 2>/dev/null
echo "公钥文件：$PUB；本次新增 $ADDED 条。重启车机后用自己的私钥 SSH：ssh -i ~/.ssh/id_ed25519 root@10.173.189.1"