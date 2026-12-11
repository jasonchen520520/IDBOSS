#!/bin/sh
# ==========================================================
# IDBOSS v1.2 —— 车机插件框架（自造，等效 BetterMEB 的加载器）
#
# v1.2 变更（2026-12-11）：把官方契约补齐，官方插件包不改代码就能跑
#   1 manifest 新增 dir 字段：cd 到插件真实目录，而不是框架自己的目录
#   2 补上 PLUGIN_ID / PLUGIN_CONFIG（官方 run.sh 会查这两个变量）
#   3 插件目录自带的 config.json 会拷到 PLUGIN_CONFIG，没有就用空文件
#   4 新增 configd（8080 配置接口），让要读配置的插件（N-SPORT）能起来
#
# 职责：
#   1 开机等 HMI 稳定后，按每个插件的 manifest.json 自动拉起
#   2 常驻保活：插件掉了自动重启，次数按 manifest 的 restart.max_retries
#   3 断电重启不丢：pid 带进程启动时刻校验，避免“旧 pid 被复用”导致永不拉起
#   4 HMI 认不出来也不死等：30 秒等不到 HMI 也照常拉起
#   5 默认强制自启：manifest 写 autostart:false 也拉
#      想回到官方那套保守策略，touch /data/idboss/no_force_autostart
#   6 插件就绪等待改成后台，不阻塞其它插件启动
# ==========================================================

D=/data/idboss
P=$D/plugins
S=$D/state
L=$D/idboss.log
MAXLOG=262144

mkdir -p "$S" 2>/dev/null

# 加载器每次启动，清掉上一轮的冷却标记和放弃标记：断电后必须重新评估
rm -f "$S"/*.try 2>/dev/null
rm -f "$S"/*.failed 2>/dev/null

if [ -f "$L" ]; then
  sz=$(wc -c <"$L" 2>/dev/null)
  case "$sz" in ''|*[!0-9]*) sz=0;; esac
  [ "$sz" -gt "$MAXLOG" ] && mv -f "$L" "$L.1"
fi

log() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$L" 2>/dev/null; }

# 开机宽限：车机刚起来那几分钟 HMI 还没就绪、/data 刚挂上，
# 插件起不来是正常的。这段期间的失败不累加计数，也不算“放弃”，
# 否则一次冷启动就能把重试次数用光，插件从此再也不回来。
BOOT_TS=$(date +%s)
GRACE=600
grace_on() {
  [ "$(( $(date +%s) - BOOT_TS ))" -lt "$GRACE" ]
}

# 从 manifest.json 取顶层字段（用车机自带 python2 解析）
mget() {
  /usr/bin/python - "$1" "$2" <<'PYEOF' 2>/dev/null
from __future__ import print_function
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
v = d.get(sys.argv[2], "")
if isinstance(v, bool):
    v = "1" if v else "0"
elif isinstance(v, (dict, list)):
    v = ""
print(v)
PYEOF
}

# 取嵌套字段，比如 restart.max_retries
mget2() {
  /usr/bin/python - "$1" "$2" "$3" <<'PYEOF' 2>/dev/null
from __future__ import print_function
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
v = d.get(sys.argv[2], {})
if isinstance(v, dict):
    v = v.get(sys.argv[3], "")
if isinstance(v, bool):
    v = "1" if v else "0"
elif isinstance(v, (dict, list)):
    v = ""
print(v)
PYEOF
}

has_proc() {
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
    case "$c" in *"$1"*) return 0;; esac
  done
  return 1
}

hmi_pid() {
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
    case "$c" in *MIBMain*) echo "${p#/proc/}"; return 0;; esac
  done
  echo 0
}

kill_pat() {
  for p in /proc/[0-9]*; do
    [ -r "$p/cmdline" ] || continue
    c=$(tr '\000' ' ' <"$p/cmdline" 2>/dev/null)
    case "$c" in *"$1"*) kill -9 "${p#/proc/}" 2>/dev/null;; esac
  done
}

# 连子进程一起杀。插件里常再 fork 出子进程（socat、注入器），
# 只杀父会留一堆孤儿，表现为“停不掉、起冲突”。
kill_tree() { # $1=pid
  case "$1" in ''|*[!0-9]*) return 0;; esac
  for q in /proc/[0-9]*; do
    [ -r "$q/stat" ] || continue
    pp=$(cut -d' ' -f4 "$q/stat" 2>/dev/null)
    [ "$pp" = "$1" ] && kill_tree "${q#/proc/}"
  done
  kill -9 "$1" 2>/dev/null
}

# 判断 pid 文件记的进程是不是还真的活着
# 关键：比对 /proc/<pid>/stat 第 22 段（进程启动时刻）。车机重启后 pid 会被复用，
# 只看“pid 存在”会误判成插件还在跑，从此永不拉起。
pid_alive() { # $1=id
  pf=$S/$1.pid
  sf=$S/$1.start
  [ -f "$pf" ] || return 1
  pid=$(cat "$pf" 2>/dev/null)
  case "$pid" in ''|*[!0-9]*) rm -f "$pf" "$sf" 2>/dev/null; return 1;; esac
  [ -d "/proc/$pid" ] || { rm -f "$pf" "$sf" 2>/dev/null; return 1; }
  cur=$(cut -d' ' -f22 "/proc/$pid/stat" 2>/dev/null)
  old=$(cat "$sf" 2>/dev/null)
  if [ -n "$cur" ] && [ "$cur" = "$old" ]; then
    return 0
  fi
  log "pid $pid 已被别的进程占用（启动时刻不符），清掉记录"
  rm -f "$pf" "$sf" 2>/dev/null
  return 1
}

is_running() { # $1=dir
  m=$1/manifest.json
  match=$(mget "$m" match)
  if [ -n "$match" ]; then
    has_proc "$match" && return 0
    return 1
  fi
  pid_alive "$(mget "$m" id)"
}

# 后台等 ready，不占主循环
wait_ready() { # $1=id $2=tmpdir $3=timeout
  n=0
  while [ "$n" -lt "$3" ]; do
    if [ -f "$2/ready" ]; then
      log "插件 $1 就绪（${n}s）"
      rm -f "$S/$1.rc" "$S/$1.failed" 2>/dev/null
      exit 0
    fi
    sleep 1
    n=$((n + 1))
  done
  log "插件 $1 没在 ${3}s 内给 ready，继续观察（日志：$S/$1.log）"
  exit 0
}

start_one() { # $1=dir  $2=force(1=手动拉起，忽略自启开关并重置失败计数)
  dir=$1
  force=${2:-0}
  m=$dir/manifest.json
  [ -f "$m" ] || return 0
  id=$(mget "$m" id)
  [ -n "$id" ] || return 0
  en=$(mget "$m" enabled)
  [ "$en" = "1" ] || return 0

  if [ "$force" = "1" ]; then
    rm -f "$S/$id.rc" "$S/$id.failed" 2>/dev/null
  elif [ -f "$D/no_force_autostart" ]; then
    # 只有用户明确要官方那套保守策略时，才看 autostart
    as=$(mget "$m" autostart)
    [ "$as" = "0" ] && return 0
  fi

  if is_running "$dir"; then
    rm -f "$S/$id.rc" "$S/$id.failed" 2>/dev/null
    return 0
  fi

  # 连续失败上限（读 manifest 的 restart.max_retries，缺省 3）
  max=$(mget2 "$m" restart max_retries)
  case "$max" in ''|*[!0-9]*) max=3;; esac
  rc=$(cat "$S/$id.rc" 2>/dev/null)
  case "$rc" in ''|*[!0-9]*) rc=0;; esac
  if [ -f "$S/$id.failed" ] && [ "$force" != "1" ] && ! grace_on; then
    return 0
  fi
  if [ "$rc" -ge "$max" ] && [ "$max" -gt 0 ] && [ "$force" != "1" ] && ! grace_on; then
    log "插件 $id 连续 ${rc} 次没起来，暂停拉起（看 $S/$id.log；手动 idboss start $id 可重试）"
    : >"$S/$id.failed"
    return 0
  fi

  # 120 秒冷却，防止启动风暴
  st=$S/$id.try
  now=$(date +%s)
  last=$(cat "$st" 2>/dev/null)
  case "$last" in ''|*[!0-9]*) last=0;; esac
  [ $((now - last)) -lt 120 ] && return 0
  echo "$now" >"$st"

  run=$(mget "$m" run)
  envs=$(mget "$m" env)
  ent=$(mget "$m" entrypoint)
  gen=$(( $(cat "$S/$id.gen" 2>/dev/null || echo 0) + 1 ))
  echo "$gen" >"$S/$id.gen"
  rc=$((rc + 1))
  if grace_on; then
    rc=$((rc - 1))
    log "开机宽限期内启动 $id（失败不计次）"
  fi
  echo "$rc" >"$S/$id.rc"

  # 官方契约模式：manifest 有 entrypoint 就按官方那套拉起
  # dir 字段指向插件的真实目录（官方包解在 /data/plugins/<id>），
  # 必须 cd 到那里，插件里面的相对路径（config.json、data/）才找得到。
  if [ -n "$ent" ]; then
    base=$(mget "$m" dir)
    [ -n "$base" ] || base=$dir
    pd=$D/data/$id
    pt=$D/tmp/$id
    cfg=$pd/config.json
    mkdir -p "$pd" "$pt" 2>/dev/null
    chmod 700 "$pd" 2>/dev/null
    rm -f "$pt/ready" 2>/dev/null
    [ -f "$base/config.json" ] && cp -f "$base/config.json" "$cfg" 2>/dev/null
    [ -f "$cfg" ] || : >"$cfg"
    [ -f "$base/$ent" ] || { log "插件 $id 缺 $base/$ent"; return 0; }
    log "启动插件 $id（entrypoint=$ent dir=$base gen=$gen 第${rc}次）"
    ( cd "$base" && PLUGIN_ID="$id" PLUGIN_DIR="$base" PLUGIN_CONFIG="$cfg" \
      PLUGIN_DATA_DIR="$pd" PLUGIN_TMP_DIR="$pt" \
      PLUGIN_GENERATION="$gen" exec sh "$ent" ) >>"$S/$id.log" 2>&1 &
    p=$!
    echo "$p" >"$S/$id.pid"
    cut -d' ' -f22 "/proc/$p/stat" 2>/dev/null >"$S/$id.start"
    to=$(mget "$m" start_timeout_sec)
    case "$to" in ''|*[!0-9]*) to=15;; esac
    wait_ready "$id" "$pt" "$to" &
    return 0
  fi

  [ -n "$run" ] || return 0
  log "启动插件 $id（第${rc}次）"
  if [ -n "$envs" ]; then
    ( env $envs sh -c "exec $run" ) >>"$S/$id.log" 2>&1 &
  else
    ( exec sh -c "$run" ) >>"$S/$id.log" 2>&1 &
  fi
  p=$!
  echo "$p" >"$S/$id.pid" 2>/dev/null
  cut -d' ' -f22 "/proc/$p/stat" 2>/dev/null >"$S/$id.start"
}

reload_on_hmi() {
  for m in "$P"/*/manifest.json; do
    [ -f "$m" ] || continue
    rl=$(mget "$m" reload_on_hmi)
    [ "$rl" = "1" ] || continue
    dir=${m%/manifest.json}
    id=$(mget "$m" id)
    match=$(mget "$m" match)
    log "HMI 变了，重注入 $id"
    [ -n "$match" ] && kill_pat "$match"
    if [ -z "$match" ]; then
      pf=$S/$id.pid
      [ -f "$pf" ] && kill_tree "$(cat "$pf" 2>/dev/null)"
    fi
    rm -f "$S/$id.try" "$S/$id.pid" "$S/$id.start" 2>/dev/null
  done
}

write_status() {
  t=$S/status.tmp
  : >"$t"
  printf '# IDBOSS 状态 %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >>"$t"
  for m in "$P"/*/manifest.json; do
    [ -f "$m" ] || continue
    dir=${m%/manifest.json}
    id=$(mget "$m" id)
    en=$(mget "$m" enabled)
    as=$(mget "$m" autostart)
    if is_running "$dir"; then r=运行; else r=停; fi
    f=''
    [ -f "$S/$id.failed" ] && f=' 已放弃'
    printf '%-22s 启用=%s 自启=%s %s%s\n' "$id" "$en" "$as" "$r" "$f" >>"$t"
  done
  mv -f "$t" "$S/status.txt" 2>/dev/null
}

log "===== IDBOSS v1.2 启动 uid=$(id -u) ====="

# 等 /data 挂载
i=0
while [ $i -lt 180 ]; do
  grep -q ' /data ' /proc/mounts 2>/dev/null && break
  sleep 1
  i=$((i + 1))
 done

write_status

LAST_HMI=0
FIRST=1
NOHMI=0
while :; do
  hp=$(hmi_pid)

  if [ "$hp" = "0" ]; then
    NOHMI=$((NOHMI + 1))
    if [ "$NOHMI" -le 3 ]; then
      [ "$FIRST" = "1" ] && { log "等 HMI"; FIRST=2; }
      sleep 10
      continue
    fi
    if [ "$NOHMI" = "4" ]; then
      log "30 秒没等到 HMI（进程名可能不同），不再死等，照常拉起插件"
    fi
  else
    NOHMI=0
    if [ "$hp" != "$LAST_HMI" ]; then
      log "HMI pid=$hp"
      if [ "$LAST_HMI" != "0" ]; then
        reload_on_hmi
      fi
      sleep 20
      LAST_HMI=$hp
    fi
  fi

  for m in "$P"/*/manifest.json; do
    [ -f "$m" ] || continue
    start_one "${m%/manifest.json}"
  done

  write_status
  sleep 20
done
