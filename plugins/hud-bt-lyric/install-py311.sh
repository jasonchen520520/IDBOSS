#!/bin/sh
# 给裁剪过的车机 Python2.7 补一个完整 Python 3.11 运行环境到 /data/idboss/py311
set -e
D=/data/idboss
if [ -x "$D/py311/bin/python3" ]; then echo "py311 already installed"; exit 0; fi
T=${1:-/tmp/py311.tar.gz}
[ -f "$T" ] || { echo "missing $T"; echo "先下载 cpython-3.11.18+20261215-aarch64-unknown-linux-gnu-install_only_stripped.tar.gz 并放到 $T"; exit 1; }
rm -rf "$D/py311"; mkdir -p "$D/py311"
tar -xzf "$T" -C "$D/py311"
if [ -d "$D/py311/python" ]; then mv "$D/py311/python"/* "$D/py311/"; rmdir "$D/py311/python"; fi
"$D/py311/bin/python3" -V
"$D/py311/bin/python3" -c "import json,socket,http.server,zipfile,tarfile,shutil,cgi; print('PY3_OK')"
