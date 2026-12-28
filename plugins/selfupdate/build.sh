#!/bin/sh
# 由 base/ 同步负载并合包；产物落 packages/
set -e
R=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p payload
cp "$R/base/store.py" payload/store.py
cp "$R/base/index.html" payload/index.html
tar czf "$R/packages/IDBOSS-ID4-底座更新-1.0.0.tar.gz" -C "$(dirname "$0")/.." selfupdate
sha256sum "$R/packages/IDBOSS-ID4-底座更新-1.0.0.tar.gz"
