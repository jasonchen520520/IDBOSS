#!/bin/sh
# turn360-blink 启动脚本：前台 exec 交给 py311，不生成多余 shell 包装进程
PY=/data/idboss/py311/bin/python3
DIR=/data/idboss/plugins/turn360-blink
[ -x "$PY" ] || { echo "缺少车机 Python3.11: $PY"; exit 1; }
exec "$PY" -B -u "$DIR/daemon.py"
