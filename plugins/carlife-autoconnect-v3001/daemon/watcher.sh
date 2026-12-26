#!/bin/sh
# CarLife 自动连接 watcher（3001 适配版，纯轮询，不依赖 rsi-subscribe / tcpdump）
#
# 职责：轮询车机本地连接管理服务，发现无线 CarLife 设备且当前未连接时，
#       发起一次 connect 请求；用户手动断开后不反复重连，等下一次设备出现边沿再武装。
#
# 运行期文件（由 supervisor 提供目录）：
#   $PLUGIN_TMP_DIR/up          首次确认本地服务可达后写入（就绪标记）
#   $PLUGIN_DATA_DIR/status      最近一次状态（key=value，供排查）
#   $PLUGIN_DATA_DIR/state.env   跨轮次的武装/设备记忆
#
# 注意：本版端点路径与字段是按 2995 上游 + 3001 采集记录推断，未在 3001 实车坐实；
#       上车先跑 probe.sh 只读核对字段，再启用本守护。

set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

DATA=${PLUGIN_DATA_DIR:?PLUGIN_DATA_DIR 未设置}
TMP=${PLUGIN_TMP_DIR:?PLUGIN_TMP_DIR 未设置}
LOG=${PLUGIN_LOG_DIR:-$DATA/log}
CFG=${PLUGIN_CONFIG:-$PLUGIN_DIR/config.json}
. "$PLUGIN_DIR/daemon/process.sh"

LOG_FILE="$LOG/watcher.log"
UP="$TMP/up"
STATE_FILE="$DATA/state.env"
STAMP="$DATA/last_attempt"
WORK="$DATA/processes"
RSI_PROC="$WORK/rsi"

# ---------- 配置：环境变量优先，其次 config.json ----------
cfg() {
    key=$1; def=$2
    if [ -n "$CFG" ] && [ -r "$CFG" ]; then
        v=$(sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\{0,1\}\([^\" ,}]*\).*/\1/p" "$CFG" | head -1)
        [ -n "$v" ] && { echo "$v"; return; }
    fi
    echo "$def"
}

INTERVAL=$(cfg poll_interval_sec 2)
COOLDOWN=$(cfg cooldown_sec 15)
CONNECT_WAIT=$(cfg connect_wait_sec 20)
SERVICE_TYPE=$(cfg service_type baiduCarlife)
KEYWORD=$(cfg service_keyword baiduCarlife)
PC_URL=$(cfg pc_mgr_url http://127.0.0.1:49531/phoneconnectionmanager)
SI_URL=$(cfg si_url http://[::1]:49533/smartphoneintegration)
USE_RSI=$(cfg use_rsi_send true)
RSI_SEND=$(cfg rsi_send /lge/app_ro/bin/rsi-send)
DEVICE_OVERRIDE=$(cfg device_uri "")

REPORTED_STATE=
SAVED_URI=
LAST_PRESENT=0
ARMED=0

log() {
    ts=$(date '+%Y-%m-%d %H:%M:%S')
    printf '%s %s\n' "$ts" "$*" >>"$LOG_FILE" || return 1
    sz=$(stat -c %s "$LOG_FILE" 2>/dev/null || echo 0)
    if [ "$sz" -gt 262144 ]; then
        mv -f "$LOG_FILE" "$LOG_FILE.1" 2>/dev/null || true
    fi
    return 0
}

# ---------- 本地 HTTP 读取 ----------
http_get() {
    # $1 = URL, $2 = 输出文件
    curl -s --max-time 3 -o "$2" -w '%{http_code}' "$1" 2>/dev/null
}

# 从 services 快照里找 CarLife 连接状态：connected / connecting / disconnected / unknown
# 快照是紧凑单行 JSON，且 device 是嵌套对象；先去掉嵌套 device 段，再按 { 分段，
# 避免 connectionState 和 type 被拆到不同片段、串到别的服务上。
carlife_state() {
    awk -v kw="$KEYWORD" '
    {
      line=$0
      gsub(/"device":\{[^}]*\}/, "", line)
      n=split(line, parts, "{")
      for (i=1;i<=n;i++){
        if (parts[i] ~ kw && match(parts[i], /"connectionState"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
          seg=substr(parts[i],RSTART,RLENGTH)
          sub(/.*"connectionState"[[:space:]]*:[[:space:]]*"/,"",seg)
          sub(/".*/,"",seg)
          print seg; found=1; exit
        }
      }
    }
    END { if (!found) print "unknown" }' "$1"
}

# services 里是否出现 CarLife 服务关键字
has_service() {
    grep -qi "$KEYWORD" "$1" 2>/dev/null
}

# 合法设备 uri：/phoneconnectionmanager/devices/<字母数字-_>
valid_device_uri() {
    case "$1" in /phoneconnectionmanager/devices/*) ;; *) return 1 ;; esac
    case "${1#/phoneconnectionmanager/devices/}" in ''|*[!a-zA-Z0-9_-]*) return 1 ;; esac
}

# 从 devices 快照挑一个 CarLife 设备 uri；优先同对象含关键字者，否则取第一个设备 uri。
# 只取 "uri":"..." 引号内的值，紧凑 JSON 一行多字段也不串值。
pick_device() {
    awk -v kw="$KEYWORD" '
    {
        rest=$0
        while (match(rest, /"uri"[[:space:]]*:[[:space:]]*"[^"]+"/)) {
            seg=substr(rest,RSTART,RLENGTH)
            val=seg
            sub(/.*"uri"[[:space:]]*:[[:space:]]*"/,"",val)
            sub(/".*/,"",val)
            if (val ~ /devices/) {
                if (first == "") first=val
                if (rest ~ kw) { print val; exit }
            }
            rest=substr(rest,RSTART+RLENGTH)
        }
    }
    END { if (first != "") print first }
    ' "$1" | head -1
}

# 已有连接条目数：上游实车字段为 deviceToReplace（连接建立后才出现）
count_connections() {
    n=$(grep -c '"deviceToReplace"' "$1" 2>/dev/null)
    [ -z "$n" ] && n=0
    echo "$n"
}

save_state() {
    {
        echo "uri=${SAVED_URI:-}"
        echo "last_present=${LAST_PRESENT:-0}"
        echo "armed=${ARMED:-0}"
    } >"$STATE_FILE.tmp.$$" 2>/dev/null && mv -f "$STATE_FILE.tmp.$$" "$STATE_FILE" 2>/dev/null
    return 0
}

load_state() {
    SAVED_URI=""; LAST_PRESENT=0; ARMED=0
    [ -f "$STATE_FILE" ] || return 0
    LAST_PRESENT=$(sed -n 's/^last_present=//p' "$STATE_FILE" | head -1)
    ARMED=$(sed -n 's/^armed=//p' "$STATE_FILE" | head -1)
    [ -z "$LAST_PRESENT" ] && LAST_PRESENT=0
    [ -z "$ARMED" ] && ARMED=0
    return 0
}

write_status() {
    if [ "$1" != "$REPORTED_STATE" ]; then
        log "state=$1"
    fi
    REPORTED_STATE=$1
    {
        echo "state=$1"
        echo "uri=${SAVED_URI:-}"
        echo "updated=$(date -u +%FT%TZ)"
    } >"$DATA/status.tmp.$$" 2>/dev/null && mv -f "$DATA/status.tmp.$$" "$DATA/status" 2>/dev/null
    return 0
}

post_connect() {
    uri=$1
    body='{"device":"'"$uri"'","type":"connect","serviceType":"'"$SERVICE_TYPE"'"}'
    log "发起连接 $uri body=$body"
    post_out="$DATA/post.json"

    if [ "$USE_RSI" = "true" ] && [ -x "$RSI_SEND" ]; then
        start_managed "$RSI_PROC" "$RSI_SEND" post /phoneconnectionmanager/connections "$body" --pretty >"$post_out" 2>&1
        rc=$?
        stop_managed "$RSI_PROC" 0
    else
        curl -s --max-time 5 -X POST "$PC_URL/connections" \
            -H 'Content-Type: application/json' \
            -d "$body" -o "$post_out" 2>/dev/null
        rc=$?
    fi

    if [ "$rc" -ne 0 ]; then
        log "连接请求失败 rc=$rc"
        return 2
    fi
    if grep -qi 'Forbidden\|Unauthorized' "$post_out" 2>/dev/null; then
        log "POST 被拒（权限层）"
        return 2
    fi

    saw=0; i=0
    while [ "$i" -lt "$CONNECT_WAIT" ]; do
        http_get "$PC_URL/services/" "$TMP/svc.json" >/dev/null 2>&1
        st=$(carlife_state "$TMP/svc.json")
        case "$st" in
            connected) log "已 connected（t+${i}s）"; return 0 ;;
            connecting) saw=1 ;;
        esac
        sleep 2; i=$((i + 2))
    done
    [ "$saw" = "1" ] && log "曾 connecting 未到 connected（手机侧未接管）" || log "未进入 connecting（最后 ${st:-unknown}）"
    return 3
}

tick() {
    # 1. 读服务快照
    code=$(http_get "$PC_URL/services/" "$TMP/svc.json")
    if [ "$code" != "200" ] || [ ! -s "$TMP/svc.json" ]; then
        # 49531 不通时再看 49533 会话端点，仅作存活参考
        si_code=$(http_get "$SI_URL/phoneInstances/" "$TMP/pi.json")
        write_status unknown
        log "服务不可达 pc=$code si=$si_code"
        return 0
    fi

    if [ ! -s "$UP" ]; then
        printf 'up pid=%s\n' "$$" >"$UP.new" && mv -f "$UP.new" "$UP"
    fi

    if ! has_service "$TMP/svc.json"; then
        SAVED_URI=""; LAST_PRESENT=0; ARMED=0
        write_status waiting_service
        save_state
        return 0
    fi

    st0=$(carlife_state "$TMP/svc.json")
    case "$st0" in
        connected|connecting|disconnected) ;;
        *) write_status unknown; return 0 ;;
    esac

    # 已经连着/正在连：不打扰，解除武装
    if [ "$st0" = "connected" ] || [ "$st0" = "connecting" ]; then
        ARMED=0
        write_status "$st0"
        save_state
        return 0
    fi

    # 2. 挑设备 uri（每次取最新快照，设备 UUID 跨重启会变，不缓存）
    uri=""
    [ -n "$DEVICE_OVERRIDE" ] && uri=$DEVICE_OVERRIDE
    if [ -z "$uri" ]; then
        dev_code=$(http_get "$PC_URL/devices/" "$TMP/dev.json")
        if [ "$dev_code" = "200" ]; then
            uri=$(pick_device "$TMP/dev.json")
        else
            uri=$SAVED_URI
        fi
    fi
    valid_device_uri "$uri" || uri=""
    SAVED_URI=$uri

    # 3. 边沿武装：设备出现 0→1 才武装；手动断开后不自动重连
    if [ -n "$uri" ]; then present=1; else present=0; fi
    if [ "$present" = "1" ] && [ "$LAST_PRESENT" = "0" ]; then
        ARMED=1
        log "设备出现，武装"
    fi
    LAST_PRESENT=$present

    if [ "$ARMED" != "1" ] || [ "$present" != "1" ]; then
        write_status "$st0"
        save_state
        return 0
    fi

    if [ -z "$uri" ]; then
        log "服务在但设备为空（蓝牙/热点未连？）"
        write_status "$st0"
        save_state
        return 0
    fi

    # 4. 冷却
    now=$(date +%s)
    if [ -f "$STAMP" ]; then
        last=$(cat "$STAMP" 2>/dev/null || echo 0)
        if [ $((now - last)) -lt "$COOLDOWN" ]; then
            write_status "$st0"
            save_state
            return 0
        fi
    fi

    # 5. 已有连接条目则跳过
    conn_code=$(http_get "$PC_URL/connections/" "$TMP/conn.json")
    if [ "$conn_code" = "200" ]; then
        n=$(count_connections "$TMP/conn.json")
        if [ "$n" -gt 0 ]; then
            log "已有 $n 个 connection 条目，本轮跳过"
            write_status "$st0"
            save_state
            return 0
        fi
    fi

    # 6. 发起连接
    post_connect "$uri" && st0=connected
    echo "$now" >"$STAMP" 2>/dev/null
    ARMED=0
    write_status "$st0"
    save_state
    return 0
}

trap 'exit 0' TERM INT

mkdir -p "$WORK" "$LOG"
log "启动 interval=${INTERVAL}s cooldown=${COOLDOWN}s svc=$PC_URL si=$SI_URL keyword=$KEYWORD"
load_state
write_status starting

while :; do
    tick
    sleep "$INTERVAL"
done
