#!/bin/sh
# 在 Linux 上交叉编译 arm64 版本；需要 Go 1.23+。
set -e
cd "$(dirname "$0")"
GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -ldflags '-s -w' -o ../light_capture .
echo "built: ../light_capture"