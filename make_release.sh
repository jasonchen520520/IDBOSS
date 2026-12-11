#!/bin/sh
# 打发布包：把要分给车友的文件打成 zip，放到 发布/ 目录
# 用法：sh make_release.sh [版本号]
set -e
cd "$(dirname "$0")"
VER=${1:-1.2}
OUT=发布
mkdir -p "$OUT"
LIST="install addkey.sh rollback idboss.sh idboss compat.sh configd.py fileman.py store.py watchdog.sh 车友安装说明.txt 说明.md docs plugins"
for f in $LIST; do
  [ -e "$f" ] || { echo "缺文件: $f"; exit 1; }
done
ZIP=$OUT/IDBOSS-$VER.zip
rm -f "$ZIP"
zip -q -X -r "$ZIP" $LIST
echo "已生成 $ZIP"
ls -l "$ZIP"
echo "--- 包内清单 ---"
unzip -l "$ZIP"
echo "--- 提示 ---"
echo "车友拿到后：解压 → 全拷到 U 盘根目录（含自己的 id_ed25519.pub）"
echo "车机 root 控制台：sh /tmp/swdlusb/install　然后　sh /tmp/swdlusb/addkey.sh　然后 reboot"
