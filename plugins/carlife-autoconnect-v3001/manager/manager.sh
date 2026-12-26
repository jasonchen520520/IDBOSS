#!/bin/sh
# carlife-autoconnect-v3001 manager (POSIX sh, busybox ash on the car)
#
# serve    start the watcher, write $PLUGIN_TMP_DIR/ready once it reports up,
#          supervise it; on TERM/INT stop this session's watcher only.
# cleanup  stop the recorded watcher, drop temp files, write CLEAN / FAILED.
#
# Only this session's processes are touched. No system service, no vw-hmi,
# no firmware file is modified.

set -u
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

DIR=${PLUGIN_DIR:?PLUGIN_DIR required}
DATA=${PLUGIN_DATA_DIR:?PLUGIN_DATA_DIR required}
TMP=${PLUGIN_TMP_DIR:?PLUGIN_TMP_DIR required}
LOG=${PLUGIN_LOG_DIR:-$DATA/log}
WORK="$DATA/processes"
WATCH="$WORK/watcher"
UP="$TMP/up"
READY="$TMP/ready"
STATUS="$TMP/cleanup.status"

. "$DIR/daemon/process.sh"

report() {
    printf '%s\n' "$1"
    printf '%s\n' "$1" >"$STATUS.new" && mv -f "$STATUS.new" "$STATUS"
}

clean() {
    failed=
    stop_managed "$WATCH" 5 || failed="$failed watcher"
    rm -f "$READY" "$READY.new" || failed="$failed ready"
    if [ -n "$failed" ]; then
        report "FAILED: could not clean$failed"
        return 1
    fi
    rm -f "$UP" "$UP.new" "$TMP/svc.json" "$TMP/dev.json" \
        "$TMP/conn.json" "$TMP/pi.json" || {
        report 'FAILED: could not remove temporary files'
        return 1
    }
    printf 'state=stopped\nupdated=%s\n' "$(date -u +%FT%TZ)" >"$DATA/status.new" &&
        mv -f "$DATA/status.new" "$DATA/status" || {
        report 'FAILED: could not update status'
        return 1
    }
    report CLEAN
}

finish() {
    exit_code=$?
    trap - 0
    trap '' TERM INT
    clean || exit_code=1
    exit "$exit_code"
}

case "${1:-}" in
    serve|cleanup) ;;
    *) echo 'usage: manager.sh serve|cleanup' >&2; exit 2 ;;
esac

trap 'exit 143' TERM INT
mkdir -p "$WORK" "$TMP" "$LOG" || exit 1
exec 9>"$DATA/supervisor.lock"

attempt=0
until flock -n 9; do
    if [ "$attempt" -ge 3 ]; then
        echo 'carlife-autoconnect: another manager owns the plugin or the lock is unavailable' >&2
        exit 1
    fi
    sleep 1 9>&-
    attempt=$((attempt + 1))
done

if [ "$1" = cleanup ]; then
    trap '' TERM INT
    clean
    exit $?
fi

clean || exit 1
rm -f "$STATUS" || exit 1
trap finish 0
trap 'exit 0' TERM INT

start_managed "$WATCH" "$DIR/daemon/watcher.sh" || exit 1

remaining=40
while [ "$remaining" -gt 0 ]; do
    managed_state "$WATCH" || break
    if [ -s "$UP" ]; then
        printf 'ready pid=%s\n' "$managed_pid" >"$READY.new" &&
            mv -f "$READY.new" "$READY" || exit 1
        while managed_state "$WATCH"; do sleep 1 9>&-; done
        echo 'carlife-autoconnect: watcher exited' >&2
        exit 1
    fi
    sleep 1 9>&-
    remaining=$((remaining - 1))
done
echo 'carlife-autoconnect: watcher failed to become ready' >&2
exit 1
