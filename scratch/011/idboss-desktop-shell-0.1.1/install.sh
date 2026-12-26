#!/bin/sh
# ID.4 IDBOOS 现代界面（原生 Go 外壳）安装脚本
# 红线：不改原厂 HMI / 不改 boot-root / 不写任何重启逻辑；失败只停服务，原厂界面保留。
set -e
DIR=$(cd "$(dirname "$0")" && pwd)
BASE=/data/idboss/aurora-skin
[ "$(id -u)" = "0" ] || { echo "need root"; exit 1; }

# 1. 停掉旧的自定义桌面/网页版 UI（若存在），避免两个 overlay 抢屏
for s in idboss-desktop.service idboss-aurora.service idboss-aurora-skin.service; do
  if systemctl list-unit-files 2>/dev/null | grep -q "^$s"; then
    systemctl stop "$s" 2>/dev/null || true
    systemctl disable "$s" 2>/dev/null || true
    echo "stopped old unit: $s"
  fi
done

# 2. 拷贝文件
mkdir -p "$BASE"
if [ "$(pwd -P)" != "$(cd "$BASE" && pwd -P)" ]; then
  cp "$DIR/aurora-skin" "$DIR/desktop-agent.jar" "$DIR/idboss-loader.jar" \
     "$DIR/start-agent.sh" "$DIR/aurora-toggle.sh" "$DIR/rollback-aurora-skin.sh" \
     "$DIR/aurora-health.sh" "$BASE/"
fi
chmod +x "$BASE/aurora-skin" "$BASE/start-agent.sh" "$BASE/aurora-toggle.sh" "$BASE/rollback-aurora-skin.sh" "$BASE/aurora-health.sh"

# 3. 环境文件
cat > /etc/default/idboss-aurora-skin <<ENV
XDG_RUNTIME_DIR=/run/platform/weston
WAYLAND_DISPLAY=wayland-0
IDBOOS_LAYER=2000
IDBOOS_ORDER=9999
ENV

# 4. systemd 单元：有界重试，耗尽即停，不拉起重启
cat > /etc/systemd/system/idboss-aurora-skin.service <<'UNIT'
[Unit]
Description=IDBoss IDBOOS Skin (native Go, no browser)
After=multi-user.target
StartLimitIntervalSec=45
StartLimitBurst=4

[Service]
Type=simple
EnvironmentFile=-/etc/default/idboss-aurora-skin
ExecStartPre=/data/idboss/aurora-skin/start-agent.sh
ExecStart=/data/idboss/aurora-skin/aurora-skin 10110
Restart=on-failure
RestartSec=3
StandardOutput=append:/data/idboss/aurora-skin/aurora.log
StandardError=append:/data/idboss/aurora-skin/aurora.log

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable idboss-aurora-skin.service
echo 1 > /dev/shm/idboss_aurora_show
systemctl restart idboss-aurora-skin.service
sleep 2
echo "installed. status:"
systemctl is-active idboss-aurora-skin.service || true
exit 0
