#!/bin/sh
# 语音扩展包一处改版本、全部跟着走：
#   VERSION / manifest.json / rules.json / run.sh 注释 / 打包 / index.json / CHECKSUMS.txt
# 好处：以后只输一次版本号，不再出现“页面写一个版本、程序里是另一个版本”。
# 用法（仓库根目录）：
#   sh scripts/bump_voice_expand.sh 0.3.1 --bin /path/to/voice-expand
#   sh scripts/bump_voice_expand.sh 0.3.1 --bin /path/to/voice-expand --no-pack   # 只改版本串
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1
PY=$(command -v python3 || echo "")
[ -n "$PY" ] || { echo "缺 python3"; exit 1; }

VER=${1:-}
[ -n "$VER" ] || { echo "用法：sh scripts/bump_voice_expand.sh <版本号> --bin <二进制路径> [--no-pack]"; exit 1; }
printf '%s' "$VER" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "版本号要写成 X.Y.Z，例如 0.3.1"; exit 1; }
shift
BIN=""; PACK=1
while [ $# -gt 0 ]; do
  case "$1" in
    --bin) BIN=${2:-}; shift 2 ;;
    --no-pack) PACK=0; shift ;;
    *) echo "不认识的参数：$1"; exit 1 ;;
  esac
done

D=plugins/voice-expand
[ -f "$D/manifest.json" ] || { echo "找不到 $D/manifest.json"; exit 1; }
NAME="IDBOSS-ID4-语音扩展包-$VER.tar.gz"
if [ -f "packages/$NAME" ]; then
  echo "packages/$NAME 已经存在：同名包不许覆盖，版本号必须往上走"
  exit 1
fi

# 1) 关键守卫：二进制里必须是新版本号，防止“包升了、程序里还是老版本”
if [ -n "$BIN" ]; then
  [ -f "$BIN" ] || { echo "二进制不存在：$BIN"; exit 1; }
  if ! strings -a "$BIN" 2>/dev/null | grep -aqE "(^|[^0-9.])$VER([^0-9.]|$)"; then
    echo "二进制里没有版本串 $VER"
    echo "先去源码把 pluginVersion / rules.go Version 改成 $VER 再编译，然后再跑本脚本。"
    exit 1
  fi
fi

# 2) 改四处版本串
printf '%s\n' "$VER" > "$D/VERSION"
"$PY" - "$D/manifest.json" "$VER" <<'EOF'
import json,sys
p,ver=sys.argv[1],sys.argv[2]
d=json.load(open(p,encoding='utf-8'))
d["version"]=ver
json.dump(d,open(p,'w',encoding='utf-8'),ensure_ascii=False,indent=2)
open(p,'a',encoding='utf-8').write("\n")
EOF
"$PY" - "$D/rules.json" "$VER" <<'EOF'
import json,sys
p,ver=sys.argv[1],sys.argv[2]
d=json.load(open(p,encoding='utf-8'))
d["version"]=ver
json.dump(d,open(p,'w',encoding='utf-8'),ensure_ascii=False,indent=2)
open(p,'a',encoding='utf-8').write("\n")
EOF
# run.sh 第 2 行注释改成新版本号（第 1 行是 #!/bin/sh，不动）
awk -v ver="$VER" 'NR==1{print;next} NR==2 && /^#[^!]/{print "# IDBOSS ID4 语音扩展包 " ver; next} {print}' "$D/run.sh" > "$D/run.sh.tmp" && mv "$D/run.sh.tmp" "$D/run.sh"
chmod 755 "$D/run.sh"

# 3) 二进制换新
if [ -n "$BIN" ]; then
  mkdir -p "$D/bin"
  [ "$BIN" = "$D/bin/voice-expand" ] || cp "$BIN" "$D/bin/voice-expand"
  chmod 755 "$D/bin/voice-expand"
fi

[ "$PACK" -eq 1 ] || { echo "版本串已改到 $VER（未打包）"; sh scripts/check_version.sh; exit $?; }

# 4) 打包（顶层 voice-expand/，不覆盖旧包）
[ -f "$D/bin/voice-expand" ] || { echo "缺少 $D/bin/voice-expand，无法打包"; exit 1; }
TMP=$(mktemp -d)
mkdir -p "$TMP/voice-expand/bin"
cp "$D/manifest.json" "$D/rules.json" "$D/run.sh" "$D/cleanup.sh" "$D/README.md" "$D/CHANGELOG.md" "$TMP/voice-expand/" 2>/dev/null
cp "$D/bin/voice-expand" "$TMP/voice-expand/bin/"
chmod 755 "$TMP/voice-expand/run.sh" "$TMP/voice-expand/cleanup.sh" "$TMP/voice-expand/bin/voice-expand"
( cd "$TMP" && tar czf "$root/packages/$NAME" voice-expand ) || { rm -rf "$TMP"; echo "打包失败"; exit 1; }
rm -rf "$TMP"

SIZE=$(wc -c < "packages/$NAME" | tr -d ' ')
SHA=$(sha256sum "packages/$NAME" | cut -d' ' -f1)
URLPATH=$(printf 'packages/%s' "$NAME" | "$PY" -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.stdin.read().strip()))')

# 5) index.json：版本、下载地址、体积、哈希一起改
"$PY" - "$VER" "$URLPATH" "$SIZE" "$SHA" <<'EOF'
import json,sys
ver,url,size,sha=sys.argv[1],sys.argv[2],int(sys.argv[3]),sys.argv[4]
p="index.json"
d=json.load(open(p,encoding='utf-8'))
for it in d.get("plugins",[]):
    if it.get("id")=="voice-expand":
        it["version"]=ver
        it["file_url"]="https://raw.githubusercontent.com/jasonchen520520/IDBOSS-ID4/main/"+url
        it["size"]=size
        it["sha256"]=sha
        break
else:
    print("index.json 里没有 voice-expand"); sys.exit(1)
json.dump(d,open(p,'w',encoding='utf-8'),ensure_ascii=False,indent=2)
open(p,'a',encoding='utf-8').write("\n")
EOF

# 6) 校验清单
if [ -f packages/CHECKSUMS.txt ]; then
  grep -q "  $NAME\$" packages/CHECKSUMS.txt || printf '%s  %s\n' "$SHA" "$NAME" >> packages/CHECKSUMS.txt
  sed -i "s|^[0-9a-f]\{64\}  $NAME\$|$SHA  $NAME|" packages/CHECKSUMS.txt
fi

echo "已升到 $VER：$NAME（$SIZE 字节，sha256 $SHA）"
sh scripts/check_version.sh || exit 1
sh scripts/check_packages.sh || exit 1
