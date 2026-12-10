#!/bin/sh
# 打发布包：把要分给车友的文件打成 zip，放到 发布/ 目录
# 用法：sh make_release.sh
set -e
cd "$(dirname "$0")"
VER=${1:-1.0}
OUT=发布
mkdir -p "$OUT"
LIST="install rollback idboos.sh idboos fileman.py store.py 车友安装说明.txt 说明.md"
for f in $LIST; do
  [ -f "$f" ] || { echo "缺文件: $f"; exit 1; }
done
ZIP=$OUT/IDBoos-$VER.zip
rm -f "$ZIP"
zip -q -X "$ZIP" $LIST
echo "已生成 $ZIP"
ls -l "$ZIP"
echo "--- 包内清单 ---"
unzip -l "$ZIP"
echo "--- 提示 ---"
echo "车友拿到后：解压 → 全拷到 U 盘根目录 → 车机 root 控制台敲 sh /tmp/swdlusb/install"
