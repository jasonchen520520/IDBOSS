#!/bin/sh
# HUD 歌词：多套方案一次试完，只发文本、不动系统。
# 用法：
#   sh hud_lab.sh                 全流程（先看清有什么，再挨个点）
#   sh hud_lab.sh "歌词" 3        只复点候选 3
A=http://127.0.0.1:8097
M=${1:-IDBOSS歌词测试}
DRILL=${2:-0}
LOG=/data/idboss/logs/hud_lab_$(date +%Y%m%d_%H%M%S).log
mkdir -p /data/idboss/logs 2>/dev/null

say() { echo "$*" | tee -a "$LOG"; }
get() { say "==== $1"; curl -s --max-time 45 "$A$2" | tee -a "$LOG"; say ""; }

say "开始 $(date '+%F %T')  标记=$M 复点=${DRILL}"
if ! curl -s --max-time 3 "$A/ping" >/dev/null 2>&1; then
  say "代理没跑：先 sh /tmp/swdlusb/idboss/agent/start-agent.sh"
  exit 1
fi

if [ "$DRILL" != "0" ]; then
  say "==== 只复点第 $DRILL 个"
  curl -s --max-time 30 -G \
    --data "q=hud" --data "drill=$DRILL" --data-urlencode "arg=$M" \
    "$A/hud?try=1" | tee -a "$LOG"
  say ""
  say "日志：$LOG"
  exit 0
fi

# ---- 第一步：看清这台车有什么 ----
get "1) HUD 相关类的方法全量" "/probe?q=hud&all=1&max=40"
get "2) HUD 类里吃字符串的候选" "/hud?list=1&q=hud"
get "3) arhud 服务候选" "/hud?list=1&q=arhud"
get "4) kombi(仪表)候选" "/hud?list=1&q=kombi"
get "5) sds(语音提示槽)候选" "/hud?list=1&q=sds"

# ---- 第二步：挨个点，抬头看 HUD ----
say "==== 6) 开始挨个点，间隔 2.5 秒。抬头看 HUD，第几个出现字就记序号。"
say "出现字后可以 Ctrl+C 停下，再跑：sh hud_lab.sh \"$M\" <序号>"
curl -s --max-time 300 -G \
  --data "q=hud" --data "gap=2500" --data-urlencode "arg=$M" \
  "$A/hud?try=1" | tee -a "$LOG"
say ""

say "日志：$LOG"
say "把日志整段发回来，按命中的序号做定向推送成品。"
