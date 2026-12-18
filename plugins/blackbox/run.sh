#!/bin/sh
# 黑匣子（IDBOSS 插件）
# 作用：定时把车机状态写进 /data/idboss/logs/blackbox.log
#       车机哪天"又没了"，从这里能看出是哪个入口先掉的、几点掉的
# 契约：官方 entrypoint 模式（IDBoss 兼容）；写 $PLUGIN_TMP_DIR/ready 表示就绪
# 作者：IDBOSS 项目（entrypoint 契约写法参考官方 bench-console）
#
# v1.1 改了三处：
#   1 进程计数不再用 ps（busybox 的 ps 默认只显示进程名，匹配全路径会误报 0），
#     改成扫 /proc/*/cmdline，跟框架用同一套判断
#   2 每次快照标一个 boot=，按 uptime 判断冷启动还是热重启，
#     断电后第二天回来一看就知道这次到底有没有真断过电
#   3 多记一行 failed=，直接从加载器状态文件里数"已放弃"的插件，
#     谁起不来一眼就能看到，不用翻别的日志
set -u
: "${PLUGIN_DIR:?}"
: "${PLUGIN_TMP_DIR:?}"

D=/data/idboss/logs
L="$D/blackbox.log"
ST=/data/idboss/state/status.txt
mkdir -p "$D" "$PLUGIN_TMP_DIR" 2>/dev/null || true
: >>"$L" 2>/dev/null || true

say() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$L" 2>/dev/null || true; }

# 超过 512KB 轮转一份，只留两份
sz=$(wc -c <"$L" 2>/dev/null || echo 0)
case "$sz" in
    ''|*[!0-9]*) sz=0 ;;
esac
if [ "$sz" -gt 524288 ]; then
    rm -f "$L.1" 2>/dev/null || true
    mv -f "$L" "$L.1" 2>/dev/null || true
fi

# /proc/net/tcp 里端口是十六进制：22=0016 8090=1F9A 8091=1F9B 4445=115D
port_open() {
    if grep -q ":$1 " /proc/net/tcp 2>/dev/null; then echo 1; else echo 0; fi
}

# 按 cmdline 数进程：$1 传一段唯一字符串
cnt_pat() {
    n=0
    for p in /proc/[0-9]*; do
        [ -r "$p/cmdline" ] || continue
        c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
        case "$c" in
            *"$1"*) n=$((n + 1)) ;;
        esac
    done
    echo "$n"
}

snap() {
    up=$(cut -d' ' -f1 /proc/uptime 2>/dev/null || echo 0)
    upi=${up%.*}
    case "$upi" in ''|*[!0-9]*) upi=0 ;; esac
    if [ "$upi" -lt 180 ]; then boot=冷启动; else boot=热重启; fi

    say "--- 快照 ---"
    say "boot=$boot uptime=${up}s kernel=$(uname -r 2>/dev/null || echo n/a)"
    say "load=$(cat /proc/loadavg 2>/dev/null || echo n/a)"
    say "mem=$(grep -E 'MemTotal|MemAvailable' /proc/meminfo 2>/dev/null | tr '\n' ' ')"

    sshd=$(systemctl is-active id6x-sshd.service 2>/dev/null || echo x)
    core=$(systemctl is-active idboss-core.service 2>/dev/null || echo x)
    hmi=$(cnt_pat 'MIBMain')
    socat=$(cnt_pat 'TCP-LISTEN:4445')
    say "sshd=$sshd core=$core hmi=$hmi socat=$socat"
    say "p22=$(port_open 0016) p4445=$(port_open 115D) p8090=$(port_open 1F9A) p8091=$(port_open 1F9B)"

    pn=$(ls -1 /data/idboss/plugins 2>/dev/null | wc -l | tr -d ' ')
    case "$pn" in ''|*[!0-9]*) pn=0 ;; esac
    # 加载器状态里标了「已放弃」的插件数量
    fn=$(grep -c '已放弃' "$ST" 2>/dev/null || echo 0)
    case "$fn" in ''|*[!0-9]*) fn=0 ;; esac
    say "plugins=$pn failed=$fn"

    miss=''
    [ "$(port_open 0016)" = 1 ] || miss="$miss 22"
    [ "$(port_open 115D)" = 1 ] || miss="$miss 4445"
    [ "$(port_open 1F9A)" = 1 ] || miss="$miss 8090"
    [ "$(port_open 1F9B)" = 1 ] || miss="$miss 8091"
    [ "$hmi" -gt 0 ] || miss="$miss HMI"
    say "缺项:${miss:- 无}"

    say "data_free=$(df -k /data 2>/dev/null | tail -1 || echo n/a)"
    say "dmesg=$(dmesg 2>/dev/null | tail -3 | tr '\n' '|')"
}

say "黑匣子启动 gen=${PLUGIN_GENERATION:-0} pid=$$ plugin_dir=$PLUGIN_DIR"
snap
printf 'ready\n' >"$PLUGIN_TMP_DIR/ready"

while :; do
    sleep 300
    snap
done
