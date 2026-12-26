#!/bin/sh
# 一键回滚：停服务、取消开机自启、隐藏 overlay；原厂界面立即可用，不重启
set -e
systemctl stop idboss-aurora-skin.service 2>/dev/null || true
systemctl disable idboss-aurora-skin.service 2>/dev/null || true
echo 0 > /dev/shm/idboss_aurora_show 2>/dev/null || true
rm -f /etc/systemd/system/idboss-aurora-skin.service
systemctl daemon-reload
echo "rolled back: service stopped & disabled, OEM visible"
