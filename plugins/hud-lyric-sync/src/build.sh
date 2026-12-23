#!/bin/sh
# 在 Linux 上交叉编译 arm64 版本；需要 Go 1.23+ 和 aarch64 C 工具链。
set -e
cd "$(dirname "$0")"
GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -ldflags '-s -w' -o ../hud_daemon .
# libar_hud.so（需要 aarch64-linux-gnu-gcc 或 NDK clang）
aarch64-linux-gnu-gcc -shared -fPIC -O2 -o ../libar_hud.so ar_hud.c -ldl -lpthread
echo "built: ../hud_daemon ../libar_hud.so"