#!/bin/sh
# 版本串一致性自检（只读，不改任何文件）
# 检查每个插件在这些地方的版本号是否一致：
#   1) plugins/<id>/VERSION（有就查）
#   2) plugins/<id>/manifest.json 的 version
#   3) plugins/<id>/rules.json 的 version（有就查）
#   4) plugins/<id>/run.sh 里第一个版本号注释
#   5) plugins/<id>/bin/* 二进制内建的版本串
#   6) index.json 里该插件的 version
# 用法（仓库根目录）：sh scripts/check_version.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root" || exit 1
PY=$(command -v python3 || command -v python || echo "")
[ -n "$PY" ] || { echo "缺 python3，无法自检"; exit 1; }
bad=0

jsonver() { # $1=文件 $2=取字段方式
  "$PY" - "$1" <<'EOF' 2>/dev/null
import json,sys
try:
    d=json.load(open(sys.argv[1],encoding='utf-8'))
except Exception:
    print(""); sys.exit()
print(str(d.get("version","")))
EOF
}

for m in plugins/*/manifest.json; do
  [ -e "$m" ] || continue
  d=$(dirname "$m")
  id=$(basename "$d")
  mv=$(jsonver "$m")
  [ -n "$mv" ] || { echo "[异常] $id：manifest.json 没有 version"; bad=1; continue; }

  # VERSION 文件
  if [ -f "$d/VERSION" ]; then
    fv=$(tr -d ' \r\n' < "$d/VERSION")
    [ "$fv" = "$mv" ] || { echo "[不一致] $id：VERSION=$fv 但 manifest=$mv"; bad=1; }
  fi

  # rules.json
  if [ -f "$d/rules.json" ]; then
    rv=$(jsonver "$d/rules.json")
    [ "$rv" = "$mv" ] || { echo "[不一致] $id：rules.json=$rv 但 manifest=$mv"; bad=1; }
  fi

  # run.sh 首行注释：只认“注释最后一段就是版本号”的写法，避免把 HMI/安卓/IP 版本误当插件版本
  if [ -f "$d/run.sh" ]; then
    cv=$(head -2 "$d/run.sh" | grep -m1 '^#' | sed 's/[[:space:]]*$//' | awk '{print $NF}' || true)
    case "$cv" in
      [0-9]*.[0-9]*.[0-9]*) [ "$cv" = "$mv" ] || { echo "[不一致] $id：run.sh 注释=$cv 但 manifest=$mv"; bad=1; } ;;
    esac
  fi

  # 二进制内建版本串：Go 会把字符串常量并进一个大字符串池，所以只做“包含”弱校验
  for b in "$d"/bin/*; do
    [ -f "$b" ] || continue
    [ -x "$b" ] || continue
    if strings -a "$b" 2>/dev/null | grep -aqE "(^|[^0-9.])$mv([^0-9.]|$)"; then :; else
      echo "[不一致] $id：二进制 $(basename "$b") 里找不到版本串 $mv（多半是程序内建版本没改）"; bad=1
    fi
  done

  # index.json
  if [ -f index.json ]; then
    iv=$("$PY" - "$id" <<'EOF' 2>/dev/null
import json,sys
d=json.load(open("index.json",encoding='utf-8'))
for p in d.get("plugins",[]):
    if p.get("id")==sys.argv[1]:
        print(str(p.get("version","")));break
EOF
)
    [ -z "$iv" ] || [ "$iv" = "$mv" ] || { echo "[不一致] $id：index.json=$iv 但 manifest=$mv"; bad=1; }
  fi
done

if [ "$bad" -eq 0 ]; then
  echo "OK：所有插件版本串一致（manifest / rules / run.sh / 二进制 / index.json）"
else
  echo "发现不一致，先修完再发版"
fi
exit "$bad"
