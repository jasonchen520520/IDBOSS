#!/bin/sh
# HMI 防无限重启保护（3001 适配版）
#
# 两道保险，纯 shell 读 /proc，不调 ManagementFactory，不碰原厂服务：
#   1. 启动门控：受保护的 HMI agent 在 READY_TIMEOUT 秒内必须就绪；超时即隔离回滚，不重试。
#   2. 重启循环监测：扫描 HMI 主进程启动时刻 / boot_id，短窗口内重启次数超限，
#      或两次重启间隔过短，即判定异常循环：停掉本插件受管子进程、写隔离标记、退出，
#      不再拉起任何我方服务，等待人工。
#
# 红线：绝不 reboot、不 systemctl restart vw-hmi、不改原厂文件；保护动作只停自己管的进程。
#
# 运行期文件：
#   $PLUGIN_TMP_DIR/up              门控通过后的就绪标记
#   $PLUGIN_DATA_DIR/status          最近状态
#   $PLUGIN_DATA_DIR/guard.state.env 上次观测到的 HMI 身份与重启事件
#   quarantine_file                  隔离标记；其他插件入口读到应直接退出，不自启

set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

DATA=${PLUGIN_DATA_DIR:?PLUGIN_DATA_DIR 未设置}
TMP=${PLUGIN_TMP_DIR:?PLUGIN_TMP_DIR 未设置}
LOG=${PLUGIN_LOG_DIR:-$DATA/log}
CFG=${PLUGIN_CONFIG:-$PLUGIN_DIR/config.json}
. "$PLUGIN_DIR/daemon/process.sh"

LOG_FILE="$LOG/watchdog.log"
UP="$TMP/up"
STATE_FILE="$DATA/guard.state.env"
TARGET_PROC="$DATA/processes/target"

cfg() {
    key=$1; def=$2
    if [ -n "$CFG" ] && [ -r "$CFG" ]; then
        v=$(sed -n "s/.*\"$key\"[[:space:]]*:[[:space:]]*\"\{0,1\}\([^\" ,}]*\).*/\1/p" "$CFG" | head -1)
        [ -n "$v" ] && { echo "$v"; return; }
    fi
    echo "$def"
}

AGENT_URL=$(cfg agent_ping_url "")
READY_TIMEOUT=$(cfg agent_ready_timeout_sec 30)
MATCH=$(cfg hmi_cmdline_match de.vw.mib.MIBMain)
MAX_RESTARTS=$(cfg max_restarts 3)
WINDOW=$(cfg restart_window_sec 300)
MIN_INTERVAL=$(cfg min_restart_interval_sec 60)
INTERVAL=$(cfg poll_interval_sec 2)
QUAR=$(cfg quarantine_file /data/idboss/state/quarantine)

LAST_PID=; LAST_START=; LAST_EVENT=; EVENTS=""; BOOT_ID=""
REPORTED_STATE=

log() {
    ts=$(date '+%Y-%m-%d %H:%M:%S')
    printf '%s %s\n' "$ts" "$*" >>"$LOG_FILE" || return 1
    sz=$(stat -c %s "$LOG_FILE" 2>/dev/null || echo 0)
    if [ "$sz" -gt 262144 ]; then
        mv -f "$LOG_FILE" "$LOG_FILE.1" 2>/dev/null || true
    fi
    return 0
}

write_status() {
    [ "$1" != "$REPORTED_STATE" ] && log "state=$1"
    REPORTED_STATE=$1
    {
        echo "state=$1"
        echo "updated=$(date -u +%FT%TZ)"
    } >"$DATA/status.tmp.$$" 2>/dev/null && mv -f "$DATA/status.tmp.$$" "$DATA/status" 2>/dev/null
}

uptime_sec() {
    cut -d'.' -f1 /proc/uptime 2>/dev/null || echo 0
}

# 探测受保护 agent 是否就绪：wget 优先，curl 兜底
ping_ok() {
    url=$1
    if [ -z "$url" ]; then return 0; fi
    if command -v wget >/dev/null 2>&1; then
        r=$(wget -q -O - --timeout=1 "$url" 2>/dev/null | tr -d '\r\n ')
    elif command -v curl >/dev/null 2>&1; then
        r=$(curl -s --max-time 1 "$url" 2>/dev/null | tr -d '\r\n ')
    else
        return 2
    fi
    case "$r" in *OK*|*ok*) return 0 ;; esac
    return 1
}

# 扫描 HMI 主进程，输出 "pid starttime"；找不到返回 1
# SNAP_FILE 仅用于离线桩测试：读取桩快照，不扫描 /proc。
# 注意：/proc/<pid>/stat 原始第 22 列才是 starttime；先剥掉 (comm) 再取第 20 列，
# 直接取原始第 20 列拿到的是线程数，会误判。
hmi_snapshot() {
    if [ -n "${SNAP_FILE:-}" ] && [ -f "$SNAP_FILE" ]; then
        cat "$SNAP_FILE" 2>/dev/null
        return 0
    fi
    for p in /proc/[0-9]*; do
        pid=${p#/proc/}
        cmd=$(tr '\0' ' ' 2>/dev/null <"$p/cmdline" 2>/dev/null) || continue
        case "$cmd" in
            *"$MATCH"*)
                line=$(cat "$p/stat" 2>/dev/null) || continue
                [ -n "$line" ] || continue
                rest=${line##*) }
                start=$(echo "$rest" | awk '{print $20}')
                [ -n "$start" ] && { echo "$pid $start"; return 0; }
                ;;
        esac
    done
    return 1
}

save_state() {
    {
        echo "last_pid=${LAST_PID:-}"
        echo "last_start=${LAST_START:-}"
        echo "last_event=${LAST_EVENT:-}"
        echo "events=${EVENTS:-}"
        echo "boot_id=${BOOT_ID:-}"
    } >"$STATE_FILE.tmp.$$" 2>/dev/null && mv -f "$STATE_FILE.tmp.$$" "$STATE_FILE" 2>/dev/null
}

load_state() {
    LAST_PID=; LAST_START=; LAST_EVENT=; EVENTS=""; BOOT_ID=""
    [ -f "$STATE_FILE" ] || return 0
    LAST_PID=$(sed -n 's/^last_pid=//p' "$STATE_FILE" | head -1)
    LAST_START=$(sed -n 's/^last_start=//p' "$STATE_FILE" | head -1)
    LAST_EVENT=$(sed -n 's/^last_event=//p' "$STATE_FILE" | head -1)
    EVENTS=$(sed -n 's/^events=//p' "$STATE_FILE" | head -1)
    BOOT_ID=$(sed -n 's/^boot_id=//p' "$STATE_FILE" | head -1)
}

quarantine() {
    reason=$1
    log "隔离触发: $reason"
    stop_managed "$TARGET_PROC" 3 2>/dev/null || true
    mkdir -p "$(dirname "$QUAR")" 2>/dev/null || true
    {
        echo "reason=$reason"
        echo "at=$(date -u +%FT%TZ)"
        echo "uptime=$(uptime_sec)"
        echo "events=$EVENTS"
        echo "hmi=${LAST_PID:-?} ${LAST_START:-?}"
    } >"$QUAR.tmp.$$" 2>/dev/null && mv -f "$QUAR.tmp.$$" "$QUAR" 2>/dev/null
    write_status quarantined
    log "已隔离：不再拉起任何我方服务，等待人工处理"
    exit 0
}

# 门控：agent 在 READY_TIMEOUT 秒（墙钟）内就绪；超时隔离。
# 按 uptime 算截止时刻，不用轮次计数，避免每次 ping 最坏 1s 叠加把时限拖到两倍。
gate() {
    [ -z "$AGENT_URL" ] && { log "未配置 agent 探测地址，跳过门控"; return 0; }
    start=$(uptime_sec)
    deadline=$((start + READY_TIMEOUT))
    while [ "$(uptime_sec)" -lt "$deadline" ]; do
        ping_ok "$AGENT_URL"; rc=$?
        if [ "$rc" -eq 0 ]; then
            log "agent 就绪（$(( $(uptime_sec) - start ))s）"
            return 0
        fi
        if [ "$rc" -eq 2 ]; then
            quarantine "缺少 wget/curl，无法探测 agent"
        fi
        sleep 1
    done
    quarantine "agent ${READY_TIMEOUT}s 内未就绪"
}

# 记一次重启事件，按窗口裁剪；超限或间隔过短即隔离
record_restart() {
    now=$(uptime_sec)
    # 裁剪窗口外事件
    kept=""
    for e in $EVENTS; do
        if [ $((now - e)) -le "$WINDOW" ]; then kept="$kept $e"; fi
    done
    EVENTS="$kept"
    EVENTS="$EVENTS $now"

    n=0
    for e in $EVENTS; do n=$((n + 1)); done

    if [ "$n" -ge "$MAX_RESTARTS" ]; then
        quarantine "${WINDOW}s 内 HMI 重启 ${n} 次（阈值 ${MAX_RESTARTS}）"
    fi
    if [ -n "$LAST_EVENT" ] && [ $((now - LAST_EVENT)) -lt "$MIN_INTERVAL" ]; then
        quarantine "两次重启间隔 $((now - LAST_EVENT))s（阈值 ${MIN_INTERVAL}s）"
    fi
    LAST_EVENT=$now
    log "记录一次 HMI 重启，事件数=${n}"
}

trap 'exit 0' TERM INT

mkdir -p "$(dirname "$QUAR")" 2>/dev/null || true

# 上一轮已隔离：本轮直接退出，不重新武装
if [ -f "$QUAR" ]; then
    write_status quarantined_prev
    log "存在既有隔离标记 $QUAR，直接退出，等待人工解除"
    exit 0
fi

log "启动 timeout=${READY_TIMEOUT}s max_restarts=${MAX_RESTARTS} window=${WINDOW}s min_interval=${MIN_INTERVAL}s"
load_state
write_status gating
gate

# 门控通过
printf 'up pid=%s\n' "$$" >"$UP.new" && mv -f "$UP.new" "$UP" || exit 1
write_status guarding

CUR_BOOT=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo "")
[ -z "$BOOT_ID" ] && BOOT_ID="$CUR_BOOT"

while :; do
    cur_boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo "")
    if [ -n "$cur_boot" ] && [ "$cur_boot" != "$BOOT_ID" ]; then
        # 整机重启后 uptime 归零，旧事件是上一轮开机的相对秒数，先清掉再记
        EVENTS=""; LAST_EVENT=""
        BOOT_ID="$cur_boot"
        record_restart
    fi

    snap=$(hmi_snapshot)
    if [ -n "$snap" ]; then
        cur_pid=${snap%% *}
        cur_start=${snap##* }
        if [ -n "$LAST_START" ] && { [ "$cur_start" != "$LAST_START" ] || [ "$cur_pid" != "$LAST_PID" ]; }; then
            record_restart
        fi
        LAST_PID=$cur_pid
        LAST_START=$cur_start
    fi

    save_state
    sleep "$INTERVAL"
done
