#!/bin/sh
# 在 Linux 上交叉编译 arm64 版本；需要 aarch64 C 工具链。
set -e
cd "$(dirname "$0")"

# 车机 glibc 2.28，libdl.so.2 独立拆分库（dlsym/dlopen 在 libdl，不在 libc）。
# 交叉工具链 glibc 2.35 已把 libdl 并入 libc，直接 -ldl 会把 dlsym 记到 libc.so.6，
# 车上报 "symbol dlsym version GLIBC_2.17 not defined in file libc.so.6"。
# 链本地 sysroot 里 2.31 真实 libdl.so.2，使 NEEDED 落到 libdl.so.2。
# daemon 本机可另编译：GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build -trimpath -ldflags '-s -w' -o ../hud_daemon .
# 包内 hud_daemon 为实车验证版（sha256 5b408569…06b7b），装包直接用包内二进制。

SYSROOT=./sysroot/aarch64-linux-gnu

# build63：源码回到车上跑通过的稳定版（HUD_CODE/car/ar_hud.c），
# 只做编译兼容（独立 libdl、关 fortify/栈保护以对齐旧二进制），不加新钩子/新导出。
aarch64-linux-gnu-gcc -shared -fPIC -O2 \
  -U_FORTIFY_SOURCE -fno-stack-protector \
  -o ../libar_hud.so ar_hud.c \
  -L"$SYSROOT" -l:libdl.so.2 -l:libpthread.so.0

echo "built: ../libar_hud.so"
