#!/bin/sh
# IDBOSS ID4 天气常驻卡片 — weather_kick.sh v5（2026-12-29）
# 背景：ID.4 原厂安卓天气App只在被拉到前台时才取数；冷启动首刷撞上网络没就绪就失败，之后不再重试，
#       桌面卡片一直“天气应用程序不可用”，只有人手点开天气 App 才有数据。
#       同车实测：车机“连着手机热点”也可能没有默认路由、DNS 解析超时，整机其实没网；
#       而车机自带“媒体流量”时（不连热点）点天气 App 反而能出数据 —— 所以 Linux 侧没网不能当门禁。
# v5 相对 v4 的改动（2026-12-29，修“出卡慢、数据越用越旧”）：
#   ① 开机不再死等 Linux 侧网络：v4 最多 30 轮×每轮约 20 秒（最坏近 10 分钟）才去补第一次；
#      v5 最多 3 轮（约 10~40 秒）就去补数，媒体流量场景不再白等；
#   ② 看守轮询 20 秒 → 10 秒，首轮立即查；网络体检 60 秒限频，不再每轮跑 nslookup/curl 长探测；
#   ③ 新增“保鲜刷新”：卡片有数据后每 30 分钟刷一次（桌面且无前台 App 时才做），
#      否则原厂自动刷新被定位授权挡掉，温度/天气/更新时间会一直停在开机那次补数的值；
#   ④ 补数等待 6 秒 → 5 秒（实测安卓 2.3~2.5 秒就推数），闪屏更短；每次补数/刷新耗时写日志。
# v6（2026-12-29，修“补数白等”）：补数改每 1 秒查卡片、一出数立刻回桌面；回桌面最多 3 秒；开机不再先跑网络体检。
# v7（2026-12-30，修“开机十几秒才出数”）：开机前 90 秒不等卡片可见；前 120 秒 3 秒一轮；boot 加 flock 防重复启动。
# v8（2026-12-30，修“补数失败后再也不补”）：补数不再拿卡片可见当门禁，按 status 走——没数据必补、有数据才保鲜；
#   同时状态与可见性合成一次请求，每轮少一次 weatherTileInfos 调用。
# v9（2026-12-30，修“重启后还是十几秒/几十秒才出数”）：开机前 120 秒不判前台——实测开机时 androidRunningApp
#   挂着还在启动的安卓进程，老逻辑一直“有前台就不抢”，白等 40 秒；入口接口没起来（安卓未就绪）改 2 秒重试，不吃 15 秒退避。
# v10（2026-12-30，实车复测后收口）：
#   ① 计时全换成 /proc/uptime 单调秒：开机早期 RTC 没校准（日志出现 2025-12-02），date +%s 会跳，
#      “前 120 秒快速窗口”和日志里的耗时都算不准。现在每行日志带 [up=Xs]，下次开机可以直接量。
#   ② 开机头 90 秒只探安卓入口：v9 每轮先查卡片+前景 App（各 5 秒超时），安卓没起来时每轮白花约 10 秒；
#      现在入口没起来就 1 秒重试、curl 超时收到 2 秒，入口一露面立刻补数。
#   ③ 保鲜刷新不再死等 5 秒：每 1 秒比一次卡片内容，一变就回桌面，最多等 WAIT_OPEN 秒。
#   ④ 修 boot 把锁遗传给 watch 的漏洞：v9 的 boot 加锁后直接 spawn watch，watch 继承 fd，锁跟着 watch 走；
#      boot 一旦被杀锁不释放，新 boot 永远起不来，“崩了自动就位”等于没有。现在 spawn 时显式关掉 fd 7。
#   ⑤ boot 看护 30 秒 → 5 秒：watch 被关/崩，5 秒内自动就位。
# 用法：weather_kick.sh check | kick | watch | boot

set -u
AC="http://[::1]:49703"
DIC="http://[::1]:49704"
DIR=/data/local/weather
LOG=$DIR/weather_kick.log
LOCK=$DIR/weather_kick.lock
STATE=$DIR/last_ok
WAIT_OPEN=${WAIT_OPEN:-5}
WAIT_MAX=${WAIT_MAX:-6}
REFRESH=${REFRESH:-1800}
PROBE=https://hu-mod4.mosc.faw-vw.com
JT=${JT:-5}

mkdir -p "$DIR"
now() { cut -d. -f1 /proc/uptime 2>/dev/null || date +%s; }
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [up=$(now)s] $*" >>"$LOG"; }
json() { curl -s --max-time "$JT" "$1" 2>/dev/null; }

# ---------- 网络自愈 ----------
have_route() { ip route show default 2>/dev/null | grep -q . ; }

add_route() {
  bssid=$(iw dev wlan0 link 2>/dev/null | sed -n 's/^Connected to \([0-9a-fA-F:]*\).*/\1/p')
  [ -n "$bssid" ] || return 1
  gw=$(ip neigh 2>/dev/null | awk -v m="$bssid" '$0 ~ m && $0 ~ /wlan0/ {print $1}' | head -1)
  [ -n "$gw" ] || return 1
  ip route add default via "$gw" dev wlan0 2>/dev/null
  log "net: default via $gw -> $(have_route && echo ok || echo fail)"
  have_route
}

dns_ok() { nslookup hu-mod4.mosc.faw-vw.com 2>/dev/null | grep -q '^Address' ; }

fix_dns() {
  cp /etc/resolv.conf "$DIR/resolv.conf.bak" 2>/dev/null
  printf 'nameserver 223.5.5.5\nnameserver 119.29.29.29\n' >/etc/resolv.conf
  log "net: dns replaced -> $(dns_ok && echo ok || echo fail)"
}

net_ok() {
  code=$(curl -s -o /dev/null -m 4 -w '%{http_code}' "$PROBE" 2>/dev/null)
  case "$code" in 2*|3*|4*|5*) return 0 ;; esac
  return 1
}

net_fix() {
  have_route || add_route
  dns_ok || fix_dns
  if ! net_ok; then
    # 路由在但出不去（例如网关还指着不通的 .1）：拆掉按热点真实地址重建
    ip route del default 2>/dev/null
    if add_route; then dns_ok || fix_dns; fi
  fi
  net_ok
}

# ---------- 入口动态查（UUID 每次重启都变） ----------
weather_entry() {
  json "$AC/androidcontrol/appEntryPoints/" | sed 's/\\\//\//g' | tr '{' '\n' \
    | grep '"name":"com.archermind.weatheronline"' \
    | sed -n 's/.*"uri":"\(\/androidcontrol\/appEntryPoints\/[^"]*\)".*/\1/p' | head -1
}

home_entry() {
  json "$DIC/displayintentcenter/entryPoints/" | sed 's/\\\//\//g' | tr '{' '\n' \
    | grep '"name":"HomeScreen"' \
    | sed -n 's/.*"uri":"\(\/displayintentcenter\/entryPoints\/[^"]*\)".*/\1/p' | head -1
}

# ---------- 卡片状态 ----------
city_tile() { json "$AC/androidcontrol/weatherTileInfos/" | tr '}' '\n' | grep curentCityWeatherTile | head -1; }
tile_status() { city_tile | sed -n 's/.*"status":"\([^"]*\)".*/\1/p'; }
tile_visible() { city_tile | grep -q '"visibility":true' && echo true || echo false; }
running_app() { json "$AC/androidcontrol/informations/" | sed -n 's/.*"androidRunningApp":"\([^"]*\)".*/\1/p'; }

kick() {
  t0=$(now)
  st0=$(tile_status)
  w="${1:-$(weather_entry)}"; h=$(home_entry)
  if [ -z "$w" ] || [ -z "$h" ]; then log "kick: entry not found (w=$w h=$h)"; return 2; fi
  r=$(curl -s --max-time 6 -X POST -H 'Content-Type: application/json' \
      -d "{\"entryPoint\":\"$w\",\"status\":\"pending\",\"type\":\"showEntryPoint\"}" \
      "$AC/androidcontrol/appEntryTransactions/" 2>/dev/null)
  case "$r" in *ok*) : ;; *) log "kick: open failed $r"; return 1 ;; esac
  # v6：不再固定等 5 秒。
  # 卡片本来没数据（补数）：每 1 秒查一次，一出数立刻回桌面，最短 1~2 秒。
  # 卡片本来有数据（30 分钟保鲜）：v10 改成每 1 秒比卡片内容，一变就回桌面（实测 2.3~2.5 秒刷回），最多等 WAIT_OPEN 秒。
  wt=0
  if [ "$st0" = "available" ]; then
    base=$(city_tile)
    i=0
    while [ "$i" -lt "${WAIT_OPEN:-5}" ]; do
      sleep 1; i=$((i+1))
      if [ "$(city_tile)" != "$base" ]; then wt="$i"; break; fi
    done
    [ "$wt" = "0" ] && wt="max"
  else
    i=0
    while [ "$i" -lt "${WAIT_MAX:-6}" ]; do
      sleep 1; i=$((i+1))
      if [ "$(tile_status)" = "available" ]; then wt="$i"; break; fi
    done
    [ "$wt" = "0" ] && wt="max"
  fi
  curl -s --max-time 6 -X POST -H 'Content-Type: application/json' \
    -d "{\"parameter\":\"\",\"showIntent\":\"$h\",\"status\":\"pending\"}" \
    "$DIC/displayintentcenter/displayIntents/" >/dev/null 2>&1
  # v6：回桌面后最多等 3 秒，看到前台已不是天气就走（原来固定 2 秒）
  i=0
  while [ "$i" -lt 3 ]; do
    sleep 1; i=$((i+1))
    case "$(running_app)" in *weatheronline*) : ;; *) break ;; esac
  done
  st=$(tile_status)
  log "kick: done status=$st cost=$(( $(now) - t0 ))s wait=${wt}s st0=${st0:-?} up=$(now)s"
  [ "$st" = "available" ]
}

check() {
  echo "route: $(have_route && ip route show default || echo none)"
  echo "dns: $(dns_ok && echo ok || echo broken)"
  echo "net: $(net_ok && echo ok || echo fail)"
  echo "tile: status=$(tile_status) visible=$(tile_visible) app=[$(running_app)] last=$(cat "$STATE" 2>/dev/null || echo -)"
}

watch() {
  exec 9>"$LOCK"
  flock -n 9 || exit 0
  t_watch=$(now)
  log "watch: start v10 pid=$$ up=$(now)s"
  backoff=15
  # v6：首轮不体检网络，先把卡补出来；之后每 60 秒体检一次（v5 首轮先跑 nslookup/curl 会白拖几秒）
  last_nf=$(date +%s)
  while :; do
    el=$(( $(now) - t_watch ))
    # v10：开机头 90 秒只探安卓入口，没起来就 1 秒后再试（不再每轮白等卡片+前景两次 5 秒超时）
    if [ "$el" -lt 90 ]; then
      JT=2
      w=$(weather_entry)
      if [ -z "$w" ]; then sleep 1; continue; fi
    else
      JT=5
      w=""
    fi
    # 网络体检：最多 60 秒一次；v4 每轮都跑 nslookup/curl（各带超时），是出卡慢的主因之一
    if [ "$(( $(date +%s) - last_nf ))" -ge 60 ]; then
      last_nf=$(date +%s)
      { have_route && dns_ok; } || net_fix >/dev/null 2>&1
    fi
    # v8：卡片没数据就直接补，不再拿“桌面可见”当门禁。
    #     按 status 走：没数据必补，有数据才做保鲜。status/visibility 合成一次请求，每轮少一次调用。
    tile=$(city_tile)
    st=$(echo "$tile" | sed -n 's/.*"status":"\([^"]*\)".*/\1/p')
    vis=$(echo "$tile" | grep -q '"visibility":true' && echo true || echo false)
    app=$(running_app)
    if [ "$st" != "available" ]; then
      # v9：开机头 120 秒不判前台（开机初期 androidRunningApp 挂着还在启动的安卓进程，老逻辑白等 40 秒）。
      #     入口没起来时 2 秒后再试，不吃 15 秒退避。
      if [ -z "$app" ] || [ "$el" -lt 120 ]; then
        kick "$w"; rc=$?
        if [ "$rc" = "0" ]; then
          date +%s >"$STATE"; backoff=15; sleep 30
        elif [ "$rc" = "2" ]; then
          sleep 2
        else
          sleep "$backoff"; backoff=$((backoff*2)); [ $backoff -gt 60 ] && backoff=60
        fi
      fi
    elif [ "$vis" = "true" ] || [ "$el" -lt 90 ]; then
      # 卡片有数据：定时保鲜，否则温度/天气/时间一直停在开机那次（原厂 15 分钟自动刷新被定位授权挡掉）
      last=$(cat "$STATE" 2>/dev/null || echo 0)
      [ -n "$last" ] || last=0
      if [ -z "$app" ] && [ "${REFRESH:-0}" -gt 0 ] && [ "$(( $(date +%s) - last ))" -ge "$REFRESH" ]; then
        if kick; then date +%s >"$STATE"; sleep 30; else sleep 120; fi
      fi
    fi
    # v10：开机初期 2 秒一轮快速出数（v7 是 3 秒），120 秒后回到 10 秒
    if [ "$el" -lt 120 ]; then sleep 2; else sleep 10; fi
  done
}

boot() {
  # v6：开机不再先修网（天气 App 在安卓侧取数，Linux 侧修网帮不上）。
  # v7：开机钩子会被触发多次，第二份 boot 直接退出；已有 watch 就静默等待，不再刷 already running。
  # v10：spawn watch 时关掉 fd 7，否则锁跟着 watch 走，boot 一死新 boot 永远起不来。
  exec 7>"$DIR/boot.lock"
  flock -n 7 || exit 0
  log "boot: 直接补数（网络体检交给 watch）up=$(now)s"
  while :; do
    if ps -ef 2>/dev/null | grep -q "[w]eather_kick.sh watch"; then
      sleep 5
    else
      /bin/sh "$0" watch 7>&-
    fi
  done
}

case "${1:-watch}" in
  check) check ;;
  kick)  kick ;;
  watch) watch ;;
  boot)  boot ;;
  *) echo "usage: $0 check|kick|watch|boot" ;;
esac
