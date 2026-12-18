#!/bin/sh
# Run this script ON the head unit, or pipe it to `ssh root@car sh -s`.
# Inserts an idempotent boot hook into /vw/hmiroot.sh, right before runHMI.sh.
set -e

BOOT=${BOOT_SCRIPT:-/vw/hmiroot.sh}
RUNTIME=${RUNTIME:-/vw/carplay-fs}

[ -f "$BOOT" ] || { echo "missing boot script: $BOOT" >&2; exit 1; }
[ -x "$RUNTIME/watch.sh" ] || { echo "missing runtime watcher: $RUNTIME/watch.sh" >&2; exit 1; }

if grep -q "carplay-fullscreen-hook" "$BOOT"; then
  echo "hook already installed"
  exit 0
fi

[ -f "$BOOT.bak-carplay" ] || cp -p "$BOOT" "$BOOT.bak-carplay"
tmp="${BOOT}.new.$$"
awk -v runtime="$RUNTIME" '
  /\/vw\/hmi\/runHMI.sh/ && !done {
    print "\t# >>> carplay-fullscreen-hook"
    print "\tpkill -f \"/bin/sh " runtime "/watch.sh\" 2>/dev/null; rm -f " runtime "/watch.pid"
    print "\t[ -x " runtime "/watch.sh ] && nohup setsid " runtime "/watch.sh </dev/null >/dev/null 2>&1 &"
    print "\t# <<< carplay-fullscreen-hook"
    done=1
  }
  { print }
' "$BOOT" >"$tmp"

if ! grep -q "carplay-fullscreen-hook" "$tmp"; then
  rm -f "$tmp"
  echo "runHMI launch line not found in $BOOT; aborting" >&2
  exit 2
fi

mv "$tmp" "$BOOT"
chmod +x "$BOOT"
sh -n "$BOOT"
echo "hook installed in $BOOT"
