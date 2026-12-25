#!/bin/sh
# IDBOSS 天气卡片常驻 — weather_kick.sh v4（2026-12-26）
# 背景：ID.4 原厂安卓天气App只在被拉到前台时才取数；冷启动首刷撞上网络没就绪就失败，之后不再重试，
#       桌面卡片一直“天气应用程序不可用”，只有人手点开天气 App 才有数据。
#       同车实测：车机“连着手机热点”也可能没有默认路由、DNS 解析超时，整机其实没网。
# 做法：后台常驻 —— ①先把车机网络弄通（补默认路由 + 修 DNS）
#                     ②桌面天气卡可见且没数据时，替用户“开天气→等推数→回桌面”
#       不把 Linux 侧探测结果当硬门禁：车机自带“媒体流量”可能仍可用。
# 用法：weather_kick.sh check | kick | watch | boot

set -u
AC="http://[::1]:49703"
DIC="http://[::1]:49704"
DIR=/data/local/weather
LOG=$DIR/weather_kick.log
LOCK=$DIR/weather_kick.lock
WAIT_OPEN=6
PROBE=https://hu-mod4.mosc.faw-vw.com

mkdir -p "$DIR"
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG"; }
json() { curl -s --max-time 5 "$1" 2>/dev/null; }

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
  code=$(curl -s -o /dev/null -m 8 -w '%{http_code}' "$PROBE" 2>/dev/null)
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
  w=$(weather_entry); h=$(home_entry)
  if [ -z "$w" ] || [ -z "$h" ]; then log "kick: entry not found (w=$w h=$h)"; return 1; fi
  r=$(curl -s --max-time 6 -X POST -H 'Content-Type: application/json' \
      -d "{\"entryPoint\":\"$w\",\"status\":\"pending\",\"type\":\"showEntryPoint\"}" \
      "$AC/androidcontrol/appEntryTransactions/" 2>/dev/null)
  case "$r" in *ok*) : ;; *) log "kick: open failed $r"; return 1 ;; esac
  sleep "$WAIT_OPEN"
  curl -s --max-time 6 -X POST -H 'Content-Type: application/json' \
    -d "{\"parameter\":\"\",\"showIntent\":\"$h\",\"status\":\"pending\"}" \
    "$DIC/displayintentcenter/displayIntents/" >/dev/null 2>&1
  sleep 2
  st=$(tile_status)
  log "kick: done status=$st"
  [ "$st" = "available" ]
}

check() {
  echo "route: $(have_route && ip route show default || echo none)"
  echo "dns: $(dns_ok && echo ok || echo broken)"
  echo "net: $(net_ok && echo ok || echo fail)"
  echo "tile: status=$(tile_status) visible=$(tile_visible) app=[$(running_app)]"
}

watch() {
  exec 9>"$LOCK"
  flock -n 9 || { log "watch: already running"; exit 0; }
  log "watch: start pid=$$"
  backoff=30
  while :; do
    sleep 20
    if ! have_route || ! dns_ok; then net_fix >/dev/null 2>&1; fi
    [ "$(tile_visible)" = "true" ] || continue
    [ "$(tile_status)" = "available" ] && continue
    [ -n "$(running_app)" ] && continue
    net_ok || log "watch: linux 侧无网，仍试一次（车机自带媒体流量可能可用）"
    if kick; then
      backoff=30; sleep 60
    else
      sleep $backoff
      backoff=$((backoff*2)); [ $backoff -gt 600 ] && backoff=600
    fi
  done
}

boot() {
  # 开机先修网，再拉起看守（看守挂掉 10 秒内自动重起）
  i=0
  while [ $i -lt 30 ]; do
    net_fix >/dev/null 2>&1 && break
    i=$((i+1)); sleep 4
  done
  log "boot: net i=$i $(net_ok && echo ok || echo fail)"
  while :; do
    /bin/sh "$0" watch
    sleep 10
  done
}

case "${1:-watch}" in
  check) check ;;
  kick)  kick ;;
  watch) watch ;;
  boot)  boot ;;
  *) echo "usage: $0 check|kick|watch|boot" ;;
esac
