#!/bin/sh
# 快速体检：服务状态、代理、显示状态
echo "service: $(systemctl is-active idboss-aurora-skin.service 2>/dev/null || true) / enabled: $(systemctl is-enabled idboss-aurora-skin.service 2>/dev/null || true)"
echo "show file: $(cat /dev/shm/idboss_aurora_show 2>/dev/null || echo missing)"
echo "agent ping: $(wget -q -O - --timeout=1 http://127.0.0.1:8098/ping 2>/dev/null | tr -d '\r\n')"
echo "--- last log ---"
tail -n 12 /data/idboss/aurora-skin/aurora.log 2>/dev/null || true
