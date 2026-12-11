#!/bin/sh
# diagnose.sh —— 高德联网与定位状态诊断（Linux / AGL 车机）
# 由 run.sh source。只读探测，不做改动；改动全部集中在 fix_* 函数里，
# 且只在 apply=true 时调用。

PROBE_URL="https://www.amap.com"

# ---------- 进程 ----------

# 列出疑似高德进程 pid（cmdline 匹配，不猜包名）
gaode_pids() {
  _out=""
  for _c in /proc/[0-9]*/cmdline; do
    [ -r "$_c" ] || continue
    _p=${_c#/proc/}
    _p=${_p%/cmdline}
    [ "$_p" = "$$" ] && continue
    _cmd=$(tr '\000' ' ' < "$_c" 2>/dev/null) || continue
    # 排除插件自己、任何带本插件目录名的进程、shell/busybox
    case "$_cmd" in
      *gaode-location-fix*) continue ;;
    esac
    _exe=$(readlink "/proc/$_p/exe" 2>/dev/null)
    case "$_exe" in
      */bin/sh|*/bin/bash|*/bin/ash|*/busybox) continue ;;
    esac
    _lc=$(printf '%s' "$_cmd" | tr 'A-Z' 'a-z')
    case "$_lc" in
      *autonavi*|*amap*|*gaode*|*高德*)
        _out="$_out $_p"
        ;;
    esac
  done
  printf '%s\n' "$_out"
}

# 进程类型：native / jvm / android
proc_kind() {
  _maps="/proc/$1/maps"
  if [ -r "$_maps" ]; then
    if grep -q 'libjvm\.so' "$_maps" 2>/dev/null; then echo jvm; return 0; fi
    if grep -qE 'libandroid_runtime|/system/lib' "$_maps" 2>/dev/null; then echo android; return 0; fi
  fi
  _exe=$(readlink "/proc/$1/exe" 2>/dev/null)
  case "$_exe" in
    *dlx*) echo android ;;
    *) echo native ;;
  esac
}

# 进程自己打开的 GPS 类设备（硬证据：它真的有在读串口）
app_gps_fds() {
  for _f in /proc/$1/fd/*; do
    [ -e "$_f" ] || continue
    readlink "$_f" 2>/dev/null
  done | grep -E '/dev/(ttyHS|ttyUSB|ttyACM|ttyGPS|gps|gnss)' | sort -u
}

# ---------- 网络 ----------

has_default_route() {
  awk '$2=="00000000"{f=1} END{exit f?0:1}' /proc/net/route 2>/dev/null
}

iface_list() {
  ls /sys/class/net 2>/dev/null | tr '\n' ' '
}

dns_servers() {
  for _f in /etc/resolv.conf /data/resolv.conf /run/resolv.conf; do
    [ -r "$_f" ] || continue
    awk '/^nameserver/{print $2}' "$_f" 2>/dev/null
  done | sort -u | tr '\n' ' '
}

dns_conf_path() {
  if [ -e /etc/resolv.conf ]; then echo /etc/resolv.conf
  elif [ -e /data/resolv.conf ]; then echo /data/resolv.conf
  else echo ""; fi
}

# 0 = 通；返回码即 http code
http_code() {
  c=$(curl -s -o /dev/null -m 6 -w '%{http_code}' "$PROBE_URL" 2>/dev/null) || c=000
  [ -n "$c" ] || c=000
  printf '%s\n' "$c"
}

http_date_hdr() {
  curl -sI -m 6 "$PROBE_URL" 2>/dev/null | tr -d '\r' \
    | awk 'tolower($1)=="date:"{ sub(/^[Dd]ate:[[:space:]]*/, ""); print }'
}

# 输出：秒；无法计算时打印 unknown
epoch_offset() {
  _d=$1
  [ -n "$_d" ] || { echo unknown; return 1; }
  python - "$_d" <<'PY' 2>/dev/null || echo unknown
import sys, time, calendar
d = sys.argv[1]
try:
    t = calendar.timegm(time.strptime(d, "%a, %d %b %Y %H:%M:%S GMT"))
except Exception:
    sys.exit(1)
print(int(t - time.time()))
PY
}

# ---------- GPS ----------

gps_nodes() {
  _out=""
  _root=${GAODE_DEV_ROOT:-}
  for _n in "$_root"/dev/ttyHS* "$_root"/dev/ttyUSB* "$_root"/dev/ttyACM* \
            "$_root"/dev/ttyGPS* "$_root"/dev/gps* "$_root"/dev/gnss*; do
    [ -e "$_n" ] && _out="$_out $_n"
  done
  if [ -d "$_root/sys/class/gnss" ]; then
    _out="$_out [gnss-class:$(ls "$_root/sys/class/gnss" 2>/dev/null | tr '\n' ',')]"
  fi
  printf '%s\n' "$_out"
}

nmea_files() {
  for _f in /dev/shm/*gps* /dev/shm/*nmea* /tmp/*nmea* /data/*nmea* /data/*/nmea*; do
    [ -e "$_f" ] && printf '%s ' "$_f"
  done
  printf '\n'
}

# ---------- 修复 ----------

# 校时：用 HTTP Date 头把系统时间拉回。返回 0 表示成功。
fix_clock() {
  _d=$1
  _epoch=$(python - "$_d" <<'PY' 2>/dev/null
import sys, time, calendar
try:
    print(int(calendar.timegm(time.strptime(sys.argv[1], "%a, %d %b %Y %H:%M:%S GMT"))))
except Exception:
    sys.exit(1)
PY
)
  [ -n "$_epoch" ] || return 1
  _s=$(python - "$_epoch" <<'PY' 2>/dev/null
import sys, time
print(time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(int(sys.argv[1]))))
PY
)
  [ -n "$_s" ] || return 1
  date -s "$_s" >/dev/null 2>&1 || return 1
  return 0
}

# 补 DNS：仅在原解析一个都没有时写入，并留备份供 cleanup 还原
fix_dns() {
  _p=$(dns_conf_path)
  [ -n "$_p" ] || return 1
  _b="$TMP/dns.bak"
  [ -f "$_b" ] || cp "$_p" "$_b" 2>/dev/null || return 1
  printf '%s\n' "nameserver 223.5.5.5" "nameserver 119.29.29.29" >> "$_p" 2>/dev/null || return 1
  return 0
}

# GPS 节点给可读权限，记录原权限
fix_perm() {
  _changed=0
  for _n in $(gps_nodes); do
    case "$_n" in "[gnss-class:"*|"") continue ;; esac
    [ -e "$_n" ] || continue
    _mode=$(stat -c '%a' "$_n" 2>/dev/null)
    [ -n "$_mode" ] || continue
    grep -q "^$_n " "$TMP/perm.bak" 2>/dev/null && continue
    printf '%s %s\n' "$_n" "$_mode" >> "$TMP/perm.bak"
    chmod a+r "$_n" 2>/dev/null && _changed=$((_changed + 1))
  done
  [ "$_changed" -gt 0 ]
}

# ---------- 主诊断 ----------

# diag_run <apply:true|false> <fixdns:true|false>
# 结果写 $TMP/report.txt，末行 CODE=xxx
diag_run() {
  _apply=$1
  _fixdns=$2
  R="$TMP/report.txt"
  : > "$R"

  pids=$(gaode_pids | tr -s ' ')
  http=$(http_code)
  dnshdr=$(http_date_hdr)
  off=$(epoch_offset "$dnshdr")
  nodes=$(gps_nodes | tr -s ' ')
  route="-"
  has_default_route && route="有默认路由"
  [ "$route" = "-" ] && route="无默认路由"
  ifs=$(iface_list)
  dns=$(dns_servers)
  [ -n "$dns" ] || dns="(空)"
  nmea=$(nmea_files | tr -s ' ')
  [ -n "$nmea" ] || nmea="(无)"

  {
    echo "=== 高德联网与定位诊断 $(date '+%Y-%m-%d %H:%M:%S') ==="
    echo "网卡: $ifs"
    echo "路由: $route"
    echo "DNS: $dns"
    echo "探测 $PROBE_URL -> HTTP $http"
    echo "系统时间偏移: ${off}s"
    echo "GPS 节点: ${nodes:-(无)}"
    echo "NMEA 文件: $nmea"
  } >> "$R"

  app_gps=""
  if [ -z "$(echo "$pids" | tr -d ' ')" ]; then
    echo "高德进程: 未发现" >> "$R"
  else
    for _pid in $pids; do
      _exe=$(readlink "/proc/$_pid/exe" 2>/dev/null)
      _kind=$(proc_kind "$_pid")
      _fd=$(app_gps_fds "$_pid" | tr '\n' ' ')
      echo "高德进程: pid=$_pid kind=$_kind exe=${_exe:-?} gps_fd=${_fd:-(无)}" >> "$R"
      [ -n "$_fd" ] && app_gps="yes"
    done
  fi

  # ---- 归因 ----
  code=""
  if [ -z "$(echo "$pids" | tr -d ' ')" ]; then
    code="E_NO_APP"
    why="车机上没找到高德进程，先在车机里打开高德再回来测"
  elif ! has_default_route; then
    code="A_NO_NET"
    why="车机没有默认路由，整机没有可用外网"
  elif [ "$http" = "000" ]; then
    case "$off" in
      unknown) code="A_NO_NET"; why="探测不通，且拿不到服务器时间，网络层不可达" ;;
      *)
        if [ "$off" -gt 300 ] || [ "$off" -lt -300 ]; then
          code="B_TIME_BAD"
          why="系统时间偏 ${off}s，TLS 握手会失败，高德表现为连不上网"
        else
          code="A_NO_NET"
          why="有路由但连不到域名，DNS 或链路有问题"
        fi
        ;;
    esac
  elif [ -z "$(echo "$nodes" | tr -d ' ')" ]; then
    code="C_NO_GPS"
    why="系统没有任何 GPS 设备节点，高德拿不到真实坐标"
  elif [ -z "$app_gps" ]; then
    code="D_HW_OK_APP_NOT_READ"
    why="系统有 GPS 设备，但高德进程没打开它，需要往它进程里喂坐标"
  else
    code="F_OK"
    why="高德已在读 GPS 且网络正常，当前不需要修复"
  fi

  {
    echo "结论: $code —— $why"
  } >> "$R"

  # ---- 可选修复 ----
  fixlog=""
  if [ "$_apply" = "true" ]; then
    case "$code" in
      B_TIME_BAD)
        if fix_clock "$dnshdr"; then
          fixlog="已按服务器时间校时"
        else
          fixlog="校时失败（可能没有 root 或 date 不支持 -s），需手动处理"
        fi
        ;;
      A_NO_NET)
        if [ "$_fixdns" = "true" ] && [ -z "$(dns_servers | tr -d ' ')" ]; then
          if fix_dns; then fixlog="已补 DNS（原配置已备份）"; else fixlog="补 DNS 失败"; fi
        fi
        ;;
      D_HW_OK_APP_NOT_READ|C_NO_GPS)
        if fix_perm; then fixlog="已放开 GPS 节点读权限"; fi
        ;;
    esac
    [ -n "$fixlog" ] && echo "已做: $fixlog" >> "$R"
  fi

  echo "CODE=$code" >> "$R"
  cp "$R" "$STATE/gaode-location-fix.report" 2>/dev/null
  printf '%s\n' "$code"
}
