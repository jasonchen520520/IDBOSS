#!/bin/sh
# HUD 通道实测：先看库有没有加载，再写帧，再读回
PY=$(command -v python3 2>/dev/null)
[ -n "$PY" ] || PY=/usr/bin/python
FRAME=/dev/shm/hud_rect.bin
GEN=/data/idboss/plugins/hud-frame/hud_frame.py

ar_pid(){
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
    case "$c" in *AR_Creator*) echo "${p#/proc/}"; return 0;; esac
  done
  echo 0
}

case "${1:-check}" in
  check)
    pid=$(ar_pid)
    echo "AR 进程: $pid"
    [ "$pid" = 0 ] && { echo "AR 没在跑，先看 arcreator.service"; exit 1; }
    if grep -q hud_inject "/proc/$pid/maps" 2>/dev/null; then
      echo "注入库已加载 → HUD 通道可用，可以写帧"
    else
      echo "注入库没加载 → 写了也看不到，先按资料包装 LD_PRELOAD 和启动脚本"
      exit 2
    fi
    ;;
  solid)
    # 纯色试片，验通道最直接
    "$PY" "$GEN" box --zone 0,0,1,1 --color "${2:-0,0,255}" -o /tmp/f.tmp
    mv -f /tmp/f.tmp "$FRAME"
    echo "已写纯色帧，看 HUD 有没有整块变色"
    ;;
  traffic)
    # 红绿灯帧：$2=颜色 $3=秒数
    "$PY" "$GEN" traffic --light "${2:-red}" --count "${3:-16}" --theme hud --screen "${SCREEN:-1120x780}" -o /tmp/f.tmp
    mv -f /tmp/f.tmp "$FRAME"
    echo "已写红绿灯帧 ${2:-red} ${3:-16}s"
    ;;
  read)
    [ -f "$FRAME" ] || { echo "没有帧文件"; exit 1; }
    "$PY" "$GEN" check "$FRAME"
    ;;
  restore)
    rm -f "$FRAME"
    echo "已删帧文件，HUD 回到原厂画面"
    ;;
  *)
    echo "用法: hud_test.sh check|solid|traffic|read|restore"
    ;;
esac
