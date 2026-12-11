#!/bin/sh
# trigger_probe.sh  v1
# 外部触发统一探测：打转向灯 / 挂挡 / 雷达响，车机里到底谁在动。
# 一次只做一件事，日志里就只有一个事件，好对时间。
#
# 用法：
#   sh trigger_probe.sh 25 radar    只做雷达：挂 R 或人走到车尾让雷达响
#   sh trigger_probe.sh 25 left     只打左转向灯，打 3 次每次 3 秒
#   sh trigger_probe.sh 25 right    只打右转向灯
#   sh trigger_probe.sh 25 gear     只挂挡：P->R->N->D，每挡停 3 秒
#   sh trigger_probe.sh 25 brake    只踩刹车
#
# 结果：/tmp/trig_<标签>_<时间>.tgz，发我。

DUR=${1:-25}
TAG=${2:-radar}
TS=`date +%Y%m%d_%H%M%S`
OUT=/tmp/trig_${TAG}_$TS
LOG=$OUT/probe.log
mkdir -p "$OUT" 2>/dev/null
if [ ! -d "$OUT" ]; then echo "无法创建 $OUT"; exit 1; fi

say() { T=`date +%H:%M:%S`; echo "[$T] $*" >>"$LOG"; echo "[$T] $*"; }

say "===== 触发探测 标签=$TAG 时长=${DUR}s ====="
say ""

# ---------- 底子 ----------
{
  echo "=== uname ==="; uname -a
  echo "=== 摄像头节点 ==="; ls -l /dev/video* 2>/dev/null || echo 无
  echo "=== 摄像头占用 ==="; ls -l /proc/[0-9]*/fd 2>/dev/null | grep -E "video[0-9]" || echo 无
  echo "=== CAN 设备 ==="; ls -l /sys/class/net/ 2>/dev/null | grep -i can || echo 无can网卡
  echo "=== CAN 链路 ==="; ip link show 2>/dev/null | grep -iE "can[0-9]|can" || echo 无
  echo "=== CAN 工具 ==="; for t in candump cansend cangen cansniffer; do which $t 2>/dev/null; done; echo 查完
  echo "=== CAN 读取者 ==="; cat /proc/net/can/rcvlist_all 2>/dev/null || echo 无rcvlist
  echo "=== 谁开着 can socket ==="; ls -l /proc/[0-9]*/fd 2>/dev/null | grep -E "/dev/can|can_socket" || echo 无
  echo "=== car_service 车辆属性(关键) ==="; dumpsys car_service 2>/dev/null | grep -iE "turn_?light|TURN_SIGNAL|pdc|parking|gear|VehicleProperty" | head -n 40 || echo 无
  echo "=== car_service 概况 ==="; dumpsys car_service 2>/dev/null | head -n 30 || echo 无car_service
  echo "=== 车辆信号相关进程 ==="; ps -e 2>/dev/null | grep -iE "car|vehicle|signal|can|bcm|light|pdc|radar|hmi" | head -n 40
  echo "=== 影像相关包 ==="; pm list packages 2>/dev/null | grep -iE "camera|pano|avm|360|park|surround|pdc" || echo 无
  echo "=== 当前窗口 ==="; dumpsys activity activities 2>/dev/null | grep -iE "ResumedActivity" | head -n 3
} >"$OUT/base.txt" 2>&1

ps -e 2>/dev/null | tail -n +2 | awk '{print $1}' | sort -u >"$OUT/names_base.txt"

case "$TAG" in
  radar) say "现在去挂 R 挡，或让人走到车尾，让雷达响 3 次以上" ;;
  left)  say "现在打左转向灯，打灭、再打、再灭，做 3 轮" ;;
  right) say "现在打右转向灯，打灭、再打、再灭，做 3 轮" ;;
  gear)  say "现在 P->R 停 3 秒 -> N 停 3 秒 -> D 停 3 秒" ;;
  brake) say "现在踩刹车 3 秒、松 3 秒，做 3 轮" ;;
  *)     say "现在做你要测的动作" ;;
esac
say ""

# ---------- 密集采样：每秒 5 次 ----------
i=0
while [ $i -lt $DUR ]; do
  T=`date +%H:%M:%S`
  j=0
  while [ $j -lt 5 ]; do
    echo "### T $T.$j"
    ps -e 2>/dev/null | tail -n +2
    echo "### VID"
    ls -l /proc/[0-9]*/fd 2>/dev/null | grep -E "video[0-9]" || echo vid_none
    echo "### CANFD"
    ls -l /proc/[0-9]*/fd 2>/dev/null | grep -E "/dev/can" || echo can_none
    echo "### WIN"
    dumpsys activity activities 2>/dev/null | grep -iE "ResumedActivity" | head -n 1
    echo "### END"
    j=$((j+1))
  done
  sleep 1
  i=$((i+1))
done >>"$OUT/stream.txt" 2>&1

say "采样结束"

ps -e 2>/dev/null | tail -n +2 | awk '{print $1}' | sort -u >"$OUT/names_end.txt"

{
  echo "=== dmesg 尾 ==="; dmesg 2>/dev/null | tail -n 60
  echo "=== journal 尾 ==="; journalctl -n 100 --no-pager 2>/dev/null
  echo "=== logcat 尾 ==="; logcat -d -t 100 2>/dev/null | tail -n 100
  echo "=== car_service 结束态 ==="; dumpsys car_service 2>/dev/null | grep -iE "turn_?light|pdc|gear" | head -n 20 || echo 无
  echo "=== 摄像头占用(结束) ==="; ls -l /proc/[0-9]*/fd 2>/dev/null | grep -E "video[0-9]" || echo vid_none
} >"$OUT/tail.txt" 2>&1

echo "--- 期间新出现进程名(粗判) ---" >>"$LOG"
comm -13 "$OUT/names_base.txt" "$OUT/names_end.txt" >>"$LOG" 2>/dev/null

cd /tmp 2>/dev/null
tar -czf /tmp/trig_${TAG}_$TS.tgz -C /tmp trig_${TAG}_$TS 2>/dev/null
say ""
say "===== 完成 ====="
say "发我：/tmp/trig_${TAG}_$TS.tgz"
[ -f /tmp/trig_${TAG}_$TS.tgz ] && say "大小 `ls -l /tmp/trig_${TAG}_$TS.tgz | awk '{print $5}'` 字节" || say "打包失败，直接发目录 /tmp/trig_${TAG}_$TS"
