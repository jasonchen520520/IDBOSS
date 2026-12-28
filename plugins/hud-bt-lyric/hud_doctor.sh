#!/bin/sh
# HUD 一键复验脚本：只读检查，不改系统。逐项输出 PASS / WARN / FAIL，末尾汇总。
# 用法：sh /data/local/hud/hud_doctor.sh
HUD=/data/local/hud
DAEMON=$HUD/hud/hud_daemon
LIGHT=$HUD/light_capture
SO=/data/lge/ar_creator/imu/libar_probe.so
IMU=/data/lge/ar_creator/imu/imu.txt
WELCOME=/lge/app_ro/ar_creator/data/static_welcome/static_welcome_vw.png

EXP_DAEMON=decdc7540e7c76c2c8dc1a32e3bec826b32b9dc35375c3ab009a1e170bca7005
EXP_LIGHT=e05127df57bde8ddd2ab05963d1de7525ede2fc9c206623ca019fb07e7486f53
EXP_SO_MD5=558d66773f139090703d222d05bef4cb
EXP_SO_SIZE=91480

np=0; nw=0; nf=0
pass(){ np=$((np+1)); echo "PASS  $1"; }
warn(){ nw=$((nw+1)); echo "WARN  $1"; }
fail(){ nf=$((nf+1)); echo "FAIL  $1"; }

echo "===== HUD 复验 $(date '+%F %T') ====="

# 1. root
[ "$(id -u)" = "0" ] && pass "root 权限" || fail "不是 root"

# 2. 进程
pidof hud_daemon >/dev/null 2>&1 && pass "hud_daemon 在跑 pid=$(pidof hud_daemon)" || fail "hud_daemon 没在跑"
bp=""; for p in /proc/[0-9]*; do [ -r "$p/cmdline" ] && tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "bt_hud_lyric.py" && bp="$bp ${p#/proc/}"; done
[ -n "$bp" ] && pass "bt_hud_lyric.py 在跑 pid=$(echo $bp|awk '{print $1}')" || warn "bt_hud_lyric.py 未在跑（蓝牙未播放/未连接时属正常；CarLife 播放中应运行）"
if pidof light_capture >/dev/null 2>&1; then warn "发现旧 light_capture 进程（0.4.0 已移除红绿灯，不应用它）"; fi
anyw=0
for w in bt_watcher.sh carlife_watcher.sh; do
  wp=""; for p in /proc/[0-9]*; do [ -r "$p/cmdline" ] && tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "$w" && wp="$wp ${p#/proc/}"; done
  if [ -n "$wp" ]; then pass "$w 在跑 pid=$(echo $wp|awk '{print $1}')"; anyw=1; fi
done
[ "$anyw" = "1" ] && pass "已安装的 HUD 歌词看守在跑" || warn "没有 HUD 歌词看守在跑（未启用或未连接/未播放）"

# 3. 探针注入 AR 进程（枚举全部 AR_Creator 进程，不只 MainPID；AR 可能起双进程）
ar_pids=""
for p in /proc/[0-9]*; do
  [ -r "$p/cmdline" ] || continue
  if tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -Fq "AR_Creator"; then
    ar_pids="$ar_pids ${p#/proc/}"
  fi
done
if [ -z "$ar_pids" ]; then
  fail "没找到 AR_Creator 进程（自动链可能回落原厂或未起来）"
else
  hit=0; hit_env=0; ar_main=$(systemctl show -p MainPID --value arcreator.service 2>/dev/null)
  for pid in $ar_pids; do
    inmaps=0; inenv=0
    grep -Fq "libar_probe.so" "/proc/$pid/maps" 2>/dev/null && inmaps=1
    [ -r "/proc/$pid/environ" ] && tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | grep -Fq "libar_probe.so" && inenv=1
    threads=$(ls "/proc/$pid/task" 2>/dev/null | wc -l)
    wch=$(cat "/proc/$pid/wchan" 2>/dev/null)
    [ "$inmaps" = "1" ] && hit=$((hit+1))
    [ "$inenv" = "1" ] && hit_env=$((hit_env+1))
    tag=""; [ "$pid" = "$ar_main" ] && tag="(MainPID)"
    echo "      AR pid=$pid$tag threads=$threads wchan=${wch:-未知} maps_probe=$inmaps environ_probe=$inenv"
  done
  if [ "$hit" -gt 0 ]; then
    pass "探针已进 ${hit}/$(echo $ar_pids | wc -w) 个 AR 进程 maps"
    [ "$hit_env" = "0" ] && warn "AR environ 未见探针路径，核对自动链是否走了探针包装"
  else
    fail "所有 AR 进程 maps 都没探针（${ar_pids}），自动链大概率回落原厂或预加载被剥"
  fi
fi

# 4. FailureAction 必须 none
fa=$(systemctl show arcreator.service -p FailureAction --value 2>/dev/null)
[ "$fa" = "none" ] && pass "FailureAction=none" || fail "FailureAction=$fa（应为 none，崩了不能重启整车）"

# 5. 二进制校验
if [ -f "$DAEMON" ]; then
  got=$(sha256sum "$DAEMON" | awk '{print $1}')
  [ "$got" = "$EXP_DAEMON" ] && pass "hud_daemon 版本一致" || fail "hud_daemon sha256 不符：$got"
else
  fail "hud_daemon 文件不存在：$DAEMON"
fi
if [ -e "$LIGHT" ]; then
  got=$(sha256sum "$LIGHT" | awk '{print $1}')
  [ "$got" = "$EXP_LIGHT" ] && pass "light_capture 版本一致" || warn "light_capture sha256 不符：$got（可选件，不影响歌词）"
fi
if [ -f "$SO" ]; then
  sz=$(wc -c < "$SO"); md=$(md5sum "$SO" | awk '{print $1}')
  [ "$sz" = "$EXP_SO_SIZE" ] && [ "$md" = "$EXP_SO_MD5" ] && pass "探针 so 版本一致（${sz}B）" || fail "探针 so 不符：${sz}B md5=$md"
else
  fail "探针 so 不存在：$SO"
fi

# 6. daemon 状态接口
state=$(curl -s --max-time 3 http://127.0.0.1:8100/state 2>/dev/null)
case "$state" in
  *'"lyric"'*|*'"lights"'*) pass "daemon /state 有返回" ;;
  *) fail "daemon /state 无有效返回：${state:-空}" ;;
esac
echo "      state: $(echo "$state" | head -c 300)"

# 7. 帧文件在刷新
frame=/dev/shm/hud_rect.bin
if [ -f "$frame" ]; then
  m1=$(stat -c '%Y %s' "$frame"); sleep 1.5
  m2=$(stat -c '%Y %s' "$frame")
  [ "$m1" != "$m2" ] && pass "共享帧在持续刷新（$m2）" || warn "帧 1.5s 没变化（$m2），确认正在放歌/导航"
else
  fail "帧文件不存在：$frame"
fi

# 8. 急停残留
for f in /dev/shm/hud_off /dev/shm/hud_hold /tmp/hud_off /tmp/hud_hold; do
  [ -e "$f" ] && fail "急停残留 $f（探针会一直 return，什么都不画）"
done
pass "急停标记检查完成"

# 9. imu.txt 包装
if [ -f "$IMU" ]; then
  grep -Fq "libar_probe.so" "$IMU" && pass "imu.txt 预加载探针" || fail "imu.txt 没有 LD_PRELOAD 探针"
  if grep -q 'exec ./AR_Creator' "$IMU"; then
    warn "imu.txt exec 仍指原厂本体；打完亮度补丁后应改成补丁本体路径"
  else
    pass "imu.txt exec 指向补丁本体"
  fi
else
  fail "imu.txt 不存在：$IMU"
fi

# 10. 空帧备份（断连清屏回填用）
[ -f "$HUD/hud_rect_empty.bin" ] && pass "空帧备份存在" || warn "空帧备份 hud_rect_empty.bin 不存在（首次跑过 /off 后会自动生成）"

# 11. 准入端点原始响应（上车核对 T/stopped 状态用）
echo "------ 准入端点原始响应 ------"
echo "phoneInstances: $(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/phoneInstances/ 2>/dev/null | head -c 300)"
echo "sessions:       $(curl -s --max-time 2 http://[::1]:49533/smartphoneintegration/smartphoneIntegrationSessions/ 2>/dev/null | head -c 300)"

# 12. 黑欢迎图 bind
if mountpoint -q "$WELCOME" 2>/dev/null; then
  pass "黑欢迎图已 bind 覆盖"
else
  warn "黑欢迎图未 bind（欢迎页会露出原厂 ID/六边形）"
fi

# 13. 自动链回落风险
if [ -f /vw/ar_start_wait.sh ]; then
  grep -q 'libar_probe.so' /vw/ar_start_wait.sh && pass "等待脚本匹配探针名" || fail "ar_start_wait.sh 没匹配探针名，回落会丢探针"
fi

# 14. 旧/第二套注入残留
dup=$(ps -eo args 2>/dev/null | grep -E 'hud-inject|hud-lyric-bt|hud-lyric-cp|hud-lyric-cl' | grep -v grep)
[ -z "$dup" ] && pass "无第二套 HUD 注入残留" || fail "发现第二套注入进程：$dup"

echo "===== 汇总：PASS=$np WARN=$nw FAIL=$nf ====="
[ "$nf" -eq 0 ] && echo "结论：底座就位；WARN 项按提示上车复验。" || echo "结论：有 FAIL 项，先按上面 FAIL 提示处理，别急着投放。"
