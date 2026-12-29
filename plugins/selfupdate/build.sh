#!/bin/sh
# 由 base/ 同步负载并合包；产物落 packages/
set -e
cd "$(dirname "$0")"
R=$(cd ../.. && pwd)
mkdir -p payload
cp "$R/base/store.py" payload/store.py
cp "$R/base/index.html" payload/index.html
cp "$R/base/market.py" payload/market.py
tar czf "$R/packages/IDBOSS-ID4-底座更新-1.0.1.tar.gz" -C .. selfupdate
sha256sum "$R/packages/IDBOSS-ID4-底座更新-1.0.1.tar.gz"
