#!/bin/sh
# 停用/卸载：先停 watch.sh，再尽力把原厂布局恢复回去。
set -u
D=${PLUGIN_DIR:-$(cd "$(dirname "$0")" && pwd)}
T=${PLUGIN_TMP_DIR:-/tmp/carlife-fullscreen-v14}
JAVA=${JAVA:-/lge/hmi/jvm/bin/java}
TOOLS=${TOOLS:-/lge/hmi/jvm/lib/tools.jar}
LOADER="$D/attach-loader.jar"
AGENT="$D/snap-layout-v3.5f.jar"
STATUS="$D/layout14.status"
SNAP="$D/factory.state"
CMD="$D/layout14.cmd"
LOCK="$D/layout14.lock"
PORT=47671
mkdir -p "$T" 2>/dev/null || true
wp=""
[ -f "$D/watch.pid" ] && read -r wp < "$D/watch.pid" 2>/dev/null || true
pkill -f "$D/watch.sh" 2>/dev/null || true
[ -z "$wp" ] || kill "$wp" 2>/dev/null || true
rm -f "$D/watch.pid" "$T/ready" 2>/dev/null || true

hmi_pid() {
  found=""
  for cmdline in /proc/[0-9]*/cmdline; do
    [ -r "$cmdline" ] || continue
    command=$(tr '\000' ' ' < "$cmdline" 2>/dev/null) || continue
    case " $command " in
      *" de.vw.mib.MIBMain "*|*" -Dde.vw.mib.installation"*)
        candidate=${cmdline#/proc/}
        candidate=${candidate%/cmdline}
        executable=$(readlink "/proc/$candidate/exe" 2>/dev/null) || continue
        case "$executable" in */java) ;; *) continue ;; esac
        [ -z "$found" ] || return 1
        found=$candidate
        ;;
    esac
  done
  [ -n "$found" ] || return 1
  printf '%s\n' "$found"
}

# 尽力恢复原厂布局；HMI 不在或 attach 失败不影响 CLEAN，退出 CarLife 后原厂本身会重排。
pid=$(hmi_pid) || pid=""
if [ -n "$pid" ] && [ -x "$JAVA" ] && [ -f "$TOOLS" ] && [ -f "$LOADER" ] && [ -f "$AGENT" ]; then
  printf 'mode=attaching\n' > "$STATUS" 2>/dev/null || true
  "$JAVA" -cp "$TOOLS:$LOADER" carplay.loader.AttachLoader \
    --pid "$pid" --agent "$AGENT" \
    --options "action=factory;gaptop=2;status=$STATUS;state=$SNAP;cmd=$CMD;lock=$LOCK;port=$PORT;log=$D/daemon.log" \
    >>"$D/cleanup.log" 2>&1 || true
fi
rm -f "$D/layout14.lock" 2>/dev/null || true
printf 'CLEAN\n' > "$T/cleanup.status"
