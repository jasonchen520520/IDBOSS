#!/bin/sh
# IDBOSS 车机菜单。插上 U 盘后只敲这一行：
#   sh /tmp/swdlusb/run.sh
# 然后按数字选，不用记长命令。
U=/tmp/swdlusb/idboss
[ -d "$U" ] || U=/tmp/swdlusb
A=http://127.0.0.1:8097

line() { echo "----------------------------------------"; }
pause() { printf "回车继续 "; read x; }

while :; do
  clear 2>/dev/null
  echo "IDBOSS 车机菜单   $(date '+%F %T')"
  line
  echo " 1) 检查环境（root/U盘/java进程/8097）"
  echo " 2) 起代理（8097）"
  echo " 3) HUD 歌词实验（6 个方案一次试完）"
  echo " 4) 全量采集（14 段）"
  echo " 5) 看代理状态"
  echo " 0) 退出"
  line
  printf "输入数字回车: "
  read n
  case "$n" in
    1)
      echo "== 身份 =="; id
      echo "== U盘 =="; ls -d "$U" 2>/dev/null || echo "没找到 U 盘目录"
      echo "== java 进程 =="; ps | grep -i 'MIBMain\|bench.platform' | grep -v grep | head -5
      echo "== 8097 =="; grep -q " 1F99 " /proc/net/tcp /proc/net/tcp6 2>/dev/null && echo "端口在听" || echo "端口没起"
      pause ;;
    2)
      if [ -f "$U/agent/start-agent.sh" ]; then
        echo "起代理…"; sh "$U/agent/start-agent.sh"
      else
        echo "找不到 $U/agent/start-agent.sh"
      fi
      sleep 2
      echo "== ping =="; curl -s --max-time 3 "$A/ping"; echo ""
      pause ;;
    3)
      if [ -f "$U/core/hud_lab.sh" ]; then
        sh "$U/core/hud_lab.sh"
      else
        echo "找不到 $U/core/hud_lab.sh"
      fi
      pause ;;
    4)
      if [ -f "$U/collect/collect_car.sh" ]; then
        sh "$U/collect/collect_car.sh"
      else
        echo "找不到 $U/collect/collect_car.sh"
      fi
      pause ;;
    5)
      echo "== ping =="; curl -s --max-time 3 "$A/ping"; echo ""
      echo "== status =="; curl -s --max-time 3 "$A/status"; echo ""
      pause ;;
    0) exit 0 ;;
    *) echo "只认 0-5"; sleep 1 ;;
  esac
done
