#!/bin/sh
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
set -u

SCRIPT_PATH="/data/lge/wlan/hook.sh"
D="/data/lge/ssh"
KEY="$D/ssh_host_ed25519_key"
LOG="$D/boot-hook.log"
UNIT="sshd-persistent.service"
PORT="${PORT:-22}"
ALLOW_SUBNET="${ALLOW_SUBNET:-10.173.189.0/24}"
ANDROID_IP="${ANDROID_IP:-192.168.0.99}"
ADB_PORT="${ADB_PORT:-5555}"

# ==================== 1. 后台 SSH 服务逻辑 (--serve) ====================
run_serve() {
    mkdir -p "$D" 2>/dev/null; chmod 700 "$D" 2>/dev/null
    if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null || echo 0)" -ge 262144 ]; then
        mv -f "$LOG" "$LOG.1" 2>/dev/null
    fi
    exec >> "$LOG" 2>&1

    STAGE=entry
    trap 'rc=$?; if [ "$rc" -ne 0 ]; then echo "hook exit=$rc stage=$STAGE"; fi' 0
    echo "=== serve start $(date -u +%FT%TZ 2>/dev/null || date) port=$PORT ==="

    STAGE=wait-firewall
    i=0
    while [ "$i" -lt 60 ]; do
        if systemctl show firewall-manager.service -p ActiveState -p Result -p ExecMainStartTimestampMonotonic 2>/dev/null | /usr/bin/awk -F= '
            $1=="ActiveState"{d=($2=="inactive" || $2=="active")}
            $1=="Result"{ok=($2=="success")}
            $1=="ExecMainStartTimestampMonotonic"{ran=($2+0>0)}
            END{exit !(d&&ok&&ran)}'; then break; fi
        sleep 1; i=$((i+1))
    done
    echo "firewall wait: ${i}s"

    STAGE=host-key
    mkdir -p /var/run/sshd /var/empty 2>/dev/null
    chmod 755 /var/run/sshd /var/empty 2>/dev/null

    if [ ! -s "$KEY" ]; then
        if [ -s /run/sshkey ]; then
            cp /run/sshkey "$KEY"
        else
            /usr/bin/ssh-keygen -q -t ed25519 -N '' -f "$KEY"
        fi
    fi
    chmod 600 "$KEY"

    touch "$D/authorized_keys" 2>/dev/null
    chmod 600 "$D/authorized_keys" 2>/dev/null

    /usr/sbin/sshd -t -h "$KEY" -p "$PORT" || { echo "sshd -t failed"; exit 1; }

    STAGE=free-port
    if [ "$PORT" = "22" ]; then
        systemctl mask --runtime --now sshd.socket 2>/dev/null
        systemctl stop sshd.service 2>/dev/null

        wait_port=0
        while [ "$wait_port" -lt 10 ]; do
            if ! /bin/netstat -lnt 2>/dev/null | grep -q ":$PORT "; then
                break
            fi
            sleep 1
            wait_port=$((wait_port + 1))
        done
    fi

    STAGE=firewall
    /usr/sbin/iptables -C INPUT -s "$ALLOW_SUBNET" -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || \
        /usr/sbin/iptables -I INPUT -s "$ALLOW_SUBNET" -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null

    STAGE=check-port
    if /bin/netstat -lnt 2>/dev/null | grep -q ":$PORT "; then
        echo "port $PORT busy after waiting, abort"; exit 1
    fi

    # 后台异步启动 Android ADB 转发（不阻塞 SSH 快速就绪）
    run_adb &
    [ -f "/lge/app_rw/vw-net-suite/deploy.sh" ] && /bin/sh "/lge/app_rw/vw-net-suite/deploy.sh" boot >/dev/null 2>&1 &

    STAGE=start-sshd
    echo "starting sshd on $PORT"
    exec /usr/sbin/sshd -D -e -h "$KEY" -p "$PORT" \
        -o StrictModes=no \
        -o PermitRootLogin=yes \
        -o PubkeyAuthentication=yes \
        -o AuthorizedKeysFile="$D/authorized_keys" \
        -o PidFile=/run/sshd-persistent.pid
}

# ==================== 2. Android ADB 通道逻辑 (--adb) ====================
run_adb() {
    # AGL->Android 同网段必须走 br0 直连（否则被 1500 号规则塞进 4G 隧道）
    /sbin/ip -4 rule show 2>/dev/null | grep -q "to 192.168.0.0/24 lookup main" || \
        /sbin/ip -4 rule add pref 1400 to 192.168.0.0/24 lookup main 2>/dev/null
    ADB_LOG="$D/adb-setup.log"
    if [ -f "$ADB_LOG" ] && [ "$(wc -c < "$ADB_LOG" 2>/dev/null || echo 0)" -ge 262144 ]; then
        mv -f "$ADB_LOG" "$ADB_LOG.1" 2>/dev/null
    fi
    exec >> "$ADB_LOG" 2>&1
    echo "=== adb-setup start $(date -u +%FT%TZ 2>/dev/null || date) ==="

    # 1. 等待隔离链就绪（最多 120 秒）
    i=0
    while [ "$i" -lt 60 ]; do
        if /usr/sbin/iptables -nL ANDROID_ISOLATION_OUT_FILTER >/dev/null 2>&1 && \
           /usr/sbin/iptables -nL ANDROID_ISOLATION_IN_FILTER  >/dev/null 2>&1; then
            break
        fi
        sleep 2
        i=$((i + 1))
    done

    if ! /usr/sbin/iptables -nL ANDROID_ISOLATION_OUT_FILTER >/dev/null 2>&1 || \
       ! /usr/sbin/iptables -nL ANDROID_ISOLATION_IN_FILTER  >/dev/null 2>&1; then
        echo "[adb-setup] 错误: 隔离链不存在，网络服务可能没起来"
        return 1
    fi
    echo "[adb-setup] 隔离链就绪 (${i}*2s)"

    # 2. 放行 AGL -> Android 5555 出站流量
    /usr/sbin/iptables -C ANDROID_ISOLATION_OUT_FILTER -p tcp --dport "$ADB_PORT" -j ACCEPT 2>/dev/null || {
        /usr/sbin/iptables -I ANDROID_ISOLATION_OUT_FILTER 1 -p tcp --dport "$ADB_PORT" -j ACCEPT && echo "[adb-setup] 出站规则已放行"
    }

    # 3. 放行 Android -> AGL 5555 回程流量
    /usr/sbin/iptables -C ANDROID_ISOLATION_IN_FILTER -s "${ANDROID_IP}/32" -p tcp --sport "$ADB_PORT" -j ACCEPT 2>/dev/null || {
        /usr/sbin/iptables -I ANDROID_ISOLATION_IN_FILTER 1 -s "${ANDROID_IP}/32" -p tcp --sport "$ADB_PORT" -j ACCEPT && echo "[adb-setup] 入站规则已放行"
    }

    # 4. 放行 电脑 -> AGL 5555 本机端口
    /usr/sbin/iptables -C INPUT -p tcp --dport "$ADB_PORT" -j ACCEPT 2>/dev/null || {
        /usr/sbin/iptables -I INPUT 1 -p tcp --dport "$ADB_PORT" -j ACCEPT && echo "[adb-setup] 本机端口已放行"
    }

    # 5. 启动带有 5 秒快速心跳保活检测的单进程自愈守护服务
    if ! /bin/netstat -lnt 2>/dev/null | grep -q ":$ADB_PORT "; then
        setsid nohup /bin/sh -c "while true; do /usr/bin/socat TCP-LISTEN:$ADB_PORT,reuseaddr,keepalive,keepidle=5,keepintvl=2,keepcnt=2 TCP:$ANDROID_IP:$ADB_PORT,keepalive,keepidle=5,keepintvl=2,keepcnt=2 >/dev/null 2>&1; sleep 0.5; done" >/dev/null 2>&1 &
        sleep 1
        echo "[adb-setup] socat 自愈守护服务已启动 (5秒极速断开感知)"
    else
        echo "[adb-setup] socat 已在运行"
    fi

    echo "[adb-setup] 通道配置完成！在电脑端执行: adb connect 10.173.189.1:$ADB_PORT"
}

# ==================== 3. 开机触发器逻辑 (hook) ====================
run_hook() {
    if [ "$(id -u 2>/dev/null || echo 1)" -ne 0 ]; then
        echo | /bin/busybox.suid su root -c "/bin/sh $SCRIPT_PATH $*" >/dev/null 2>&1
        exit 0
    fi

    /usr/sbin/iptables -C INPUT -s "$ALLOW_SUBNET" -p tcp --dport 4445 -j ACCEPT 2>/dev/null || \
        /usr/sbin/iptables -I INPUT -s "$ALLOW_SUBNET" -p tcp --dport 4445 -j ACCEPT 2>/dev/null

    if ! /bin/netstat -lnt 2>/dev/null | grep -q ":4445 "; then
        /usr/bin/socat TCP-LISTEN:4445,reuseaddr,fork EXEC:/bin/sh,pty >/dev/null 2>&1 &
    fi

    if ! /bin/systemctl is-active --quiet "$UNIT"; then
        mkdir -p /run/systemd/system 2>/dev/null
        cat << 'UNIT_EOF' > /run/systemd/system/sshd-persistent.service
[Unit]
Description=Persistent SSH and ADB Service
After=network.target

[Service]
Type=simple
Restart=always
RestartSec=5s
KillMode=process
ExecStart=/bin/sh /data/lge/wlan/hook.sh --serve

[Install]
WantedBy=multi-user.target
UNIT_EOF
        /bin/systemctl daemon-reload
        /bin/systemctl restart "$UNIT" >/dev/null 2>&1 &
    fi

    /bin/sh /lge/app_rw/bettermeb/scripts/boot-hook.sh >/dev/null 2>&1 &

    # SmartLight / ID.Light 灯效兜底：错峰 180s，避开 wlan_startup.sh 主入口的重试窗口；
    # 走同一个自启脚本，服务已 active 时秒退（幂等），不阻塞 hook 本身。
    setsid nohup /bin/sh -c 'sleep 180; /bin/sh /data/lge/wlan/smartlight_boot.sh' >/dev/null 2>&1 &   # smartlight-hook-v2
    /data/lge/cfs/cfs_boot.sh >/dev/null 2>&1 &
    /data/lge/cfs/cfs-gesture.sh --boot >/dev/null 2>&1 &   # cfs-gesture-hook-v1
    return 0
}

# ==================== 路由入口 ====================
case "${1:-}" in
    --serve)
        run_serve
        ;;
    --adb)
        run_adb
        ;;
    *)
        run_hook "$@"
        ;;
esac

