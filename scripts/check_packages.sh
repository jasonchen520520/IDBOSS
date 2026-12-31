#!/bin/sh
# 发布前自检：
#  1) 文档里写成 packages/IDBOSS-ID4-xxx.zip|tar.gz 的下载引用，文件必须真在 packages/ 里（CHANGELOG 的历史记录不算）
#  2) CHECKSUMS.txt 必须覆盖 packages/ 里每个包，且哈希一致
#  3) 底座包只允许留最新一个
# 用法（仓库根目录）：sh scripts/check_packages.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1
bad=0

for f in $(grep -roE 'packages/IDBOSS-ID4-[^][()"'"'"' ，。；、]*\.(zip|tar\.gz)' \
            --include='*.md' --include='*.txt' --include='*.json' . 2>/dev/null \
          | grep -v 'CHANGELOG.md:' | sed 's|^[^:]*:||' | sed 's|^packages/||' | sort -u); do
  case "$f" in *%*|*"<"*|*">"*) continue ;; esac
  [ -f "packages/$f" ] || { echo "[死链] packages/$f（被文档引用但文件不存在）"; bad=1; }
done

for f in packages/*.zip packages/*.tar.gz; do
  [ -e "$f" ] || continue
  base=$(basename "$f")
  grep -q "  $base\$" packages/CHECKSUMS.txt || { echo "[漏校验] CHECKSUMS.txt 没记 $base"; bad=1; }
done
( cd packages && sha256sum -c CHECKSUMS.txt >/dev/null 2>&1 ) || { echo "[哈希不符] CHECKSUMS.txt 与实际文件对不上"; bad=1; }

n=$(ls packages/IDBOSS-ID4-1*.zip 2>/dev/null | wc -l)
[ "$n" -eq 1 ] || { echo "[旧包] packages/ 下底座包应只有 1 个，实际 $n 个"; bad=1; }

[ "$bad" -eq 0 ] && echo "OK：下载引用、校验清单、底座包数量全部对得上"
exit "$bad"
