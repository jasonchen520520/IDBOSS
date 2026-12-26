#!/bin/sh
# 只读探测：把 3001 上本地连接/投屏端点的原始读数拉回来核对字段。
# 不发 POST、不改任何状态。可在车机上直接跑：
#   sh probe.sh [输出目录]
set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
CFG="$DIR/config.json"
OUT=${1:-/data/idboss/state/carlife-ac-probe}
mkdir -p "$OUT"

cfg() {
    key=$1; def=$2
    if [ -r "$CFG" ]; then
        v=$(sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\{0,1\}\([^\" ,}]*\).*/\1/p" "$CFG" | head -1)
        [ -n "$v" ] && { echo "$v"; return; }
    fi
    echo "$def"
}

PC_URL=$(cfg pc_mgr_url http://127.0.0.1:49531/phoneconnectionmanager)
SI_URL=$(cfg si_url http://[::1]:49533/smartphoneintegration)
KEYWORD=$(cfg service_keyword baiduCarlife)
RSI_SEND=$(cfg rsi_send /lge/app_ro/bin/rsi-send)

echo "== 输出目录: $OUT =="
echo "== pc_mgr = $PC_URL"
echo "== si      = $SI_URL"
echo "== 关键字 = $KEYWORD"
echo

fetch() {
    name=$1; url=$2
    code=$(curl -s --max-time 3 -o "$OUT/$name.json" -w '%{http_code}' "$url" 2>/dev/null)
    sz=$(stat -c %s "$OUT/$name.json" 2>/dev/null || echo 0)
    hit=$(grep -qi "$KEYWORD" "$OUT/$name.json" 2>/dev/null && echo "keyword=YES" || echo "keyword=no")
    printf '%-18s http=%s bytes=%s %s\n' "$name" "$code" "$sz" "$hit"
}

fetch "pc-services"    "$PC_URL/services/"
fetch "pc-devices"     "$PC_URL/devices/"
fetch "pc-connections"  "$PC_URL/connections/"
fetch "si-phoneInstances" "$SI_URL/phoneInstances/"
fetch "si-sessions"     "$SI_URL/smartphoneIntegrationSessions/"

echo
if [ -x "$RSI_SEND" ]; then
    echo "rsi-send: 存在 ($RSI_SEND)"
else
    echo "rsi-send: 不存在或不可执行 ($RSI_SEND) —— 连接请求将走 curl POST"
fi

echo
echo "== 原始快照: $OUT/*.json =="
ls -l "$OUT"
