#!/bin/sh
# turn360-blink 清理脚本：只停本插件 python 进程，绝不碰任何 shell、原厂服务、systemd、HMI
D=/data/idboss/plugins/turn360-blink
T="$D""/daemon"".py"
SELF=$$

find_pids() {
  for pr in /proc/[0-9]*; do
    pid=${pr#/proc/}
    [ "$pid" = "$SELF" ] && continue
    [ -r "$pr/cmdline" ] || continue
    # argv[0] 必须是 python3 可执行文件，排除任何 bash/sh/ssh 命令行里提到路径的进程
    a0=$(tr '\000' '\n' <"$pr/cmdline" 2>/dev/null | sed -n '1p')
    case "$a0" in
      */python3|python3|*/python3.11|python3.11) ;;
      *) continue ;;
    esac
    # 最后一个参数（脚本路径）必须等于本插件 daemon.py
    last_arg=$(tr '\000' '\n' <"$pr/cmdline" 2>/dev/null | sed -e '/^$/d' | tail -n 1)
    [ "$last_arg" = "$T" ] && echo "$pid"
  done
}

PIDS=$(find_pids)
for p in $PIDS; do
  kill "$p" 2>/dev/null
done

i=0
while [ "$i" -lt 15 ]; do
  LEFT=""
  for p in $PIDS; do
    [ -d "/proc/$p" ] && LEFT="$LEFT $p"
  done
  [ -z "$LEFT" ] && break
  sleep 0.2 2>/dev/null || sleep 1
  i=$((i + 1))
done

for p in $PIDS; do
  if [ -d "/proc/$p" ]; then
    # 复查 argv[0] 仍是 python3，防 PID 复用误杀
    a0=$(tr '\000' '\n' <"/proc/$p/cmdline" 2>/dev/null | sed -n '1p')
    case "$a0" in
      */python3|python3|*/python3.11|python3.11) kill -9 "$p" 2>/dev/null ;;
    esac
  fi
done

echo "turn360-blink cleanup done"
exit 0
