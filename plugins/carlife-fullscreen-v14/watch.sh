#!/bin/sh
# App-Connect fullscreen watcher v21 (VW ICAS3 / skin HCN1.1.134, 1560x700).
# Watches displaymanagement for the projection surface and applies full/factory
# layout through the snapshot agent. No HMI JAR is modified at runtime.
#
# v20 SHELL COST. Same behaviour as v19, one change only: every per-tick helper
# now runs as a shell builtin instead of forking a process. Measured on this car
# (4 cores, /bin/sh -> bash): the loop forked ~10 processes per 0.10 s tick, of
# which 6 were pure text reads (cat/grep/tr). Replaced:
#   cat $STATE / $HPID / $PIDF / $APIDF  -> read -r (builtin)
#   cut+tr on /proc/uptime               -> read + ${v/./}
#   awk field 22 of /proc/<pid>/stat     -> read + set -- (builtin)
#   printf|grep -q per surface (x3/tick) -> case pattern match
#   printf|grep -o|cut|tr for the name   -> pure parameter expansion
#   grep -m1 '^mode=' $STATUS            -> read loop + case
# curl (7 ms) and sleep (0.10 s) are still processes; that is the next step.
#
# v19 PROBE. A resize makes the HMI re-composite and drop the surface for
# ~2 s, which a timer cannot tell apart from the user really leaving, so a tap
# that came back within the old 2.1 s grace window was answered only after the
# grace expired. The daemon can answer 'probe' (is CARPLAY_MAIN's Canvas there,
# 3-17 ms) so both grace windows now end as soon as the view tree says so, and
# fall back to the tick count only when the daemon cannot answer.
#
# v7 TRANSPORT. v6 spawned one attach loader JVM per apply (~320 ms of the
# tap -> fullscreen time). The agent is now loaded once and stays inside the HMI
# JVM listening on 127.0.0.1:$PORT, so an apply is one short line over a socket
# that stays open (~3 ms measured offline). The attach path is kept as a
# fallback: if the daemon is missing (HMI restarted) the next apply attaches
# again, which both applies the layout and respawns the daemon.
#
# Applies happen only when:
#   * the desired state changes (entering / leaving the projection surface),
#   * the HMI process restarted (its view tree is rebuilt with defaults),
#   * a slow safety re-check fires while the projection surface is visible.

# v21 OVERLAY. Climate / menu / assist / mode screens are drawn beside the side
# bar and their close "X" is the bar itself, so the agent now owns that window:
# it shows the bar the moment the HMI hides the stage, and hides it again with a
# short full-layout burst when the stage comes back. This watcher only has to
# stop fighting it - a layout apply while the stage is hidden is refused by the
# agent (mode=overlay) and is not retried.
#
# V2.0 CARLIFE. The same daemon now widens Baidu CarLife too. CarLife projects
# into CARLIFE_MAIN (a different view from CARPLAY_MAIN), so the agent accepts
# either one as "a projection is on screen"; CarLife's own canvas is already
# 1560 wide, it was only being clipped by the 1365-wide desktop container. That
# container is re-laid by the HMI on every CarLife resolution change, so the
# agent keeps a 400 ms watchdog that re-asserts the rects - for CarLife only,
# the CarPlay path is exactly the one that was already proven.
#
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
STATE=$DIR/layout.state
LOG=$DIR/watch.log
PIDF=$DIR/watch.pid
HPID=$DIR/hmi.pid
LOADER=$DIR/attach-loader.jar
AGENT=${AGENT:-$DIR/snap-layout-v4.jar}
SNAP=$DIR/factory.state
# Overridable, and deliberately not the bare layout.cmd name: builds V7..V11 can
# still be resident in the HMI after a hot update and keep polling their own
# mailbox, so the current build uses its own files and ignores them.
CMD=${CMD:-$DIR/layout11.cmd}
STATUS=${STATUS:-$DIR/layout11.status}
# Per-mailbox instance lock. V12 and older took a single global daemon.lock, so
# a build that is still resident in the HMI after a hot update would keep it;
# locking the mailbox file instead lets the new build start its own poller
# without a reboot, and still makes a repeated attach of the same build a no-op.
LOCK=${LOCK:-$DIR/layout11.lock}
JAVA=${JAVA:-/lge/hmi/jvm/bin/java}
TOOLS=${TOOLS:-/lge/hmi/jvm/lib/tools.jar}
GAPTOP=${GAPTOP:-2}
# V12 and older still hold 47654 in a jvm that has not restarted, so the new
# build binds its own port; the socket is diagnostic only, the mailbox is the
# transport.
PORT=${PORT:-47663}
DAEMON=${DAEMON:-1}
# v6.2 FAST POLL + RESIZE GRACE. One attach costs ~320 ms; the remaining ~1.4 s was the old
# 0.4 s tick x 3 confirm ticks. The tick is now 0.15 s and every tick count
# below was re-derived from the old 0.4 s timings.
# 340 ticks x ~0.18 s ~= 60 s: same absolute safety re-check interval.
ENFORCE_EVERY=${ENFORCE_EVERY:-1500}
# Re-applies allowed after a hold ends (climate overlay closing, CarLife
# changing resolution): the HMI rebuilds the projection container at the
# factory width, which clips the right edge until something sets it back.
REHEAL_TICKS=${REHEAL_TICKS:-12}
# Show the side bar ourselves while an overlay hides the stage. HMI already
# draws it on this build, so this stays off unless it regresses.
BARON=${BARON:-0}
# v7: the apply is now ~5 ms, so the tick itself is the dominant delay. curl
# costs ~9 ms (measured on this car), so a 0.10 s tick keeps the watcher at
# ~9 % of one core -- the same order as the old 0.15 s tick with a 320 ms apply.
POLL=${POLL:-0.10}
# One tick is enough: the agent refuses to touch a view whose Canvas is
# missing, so a too-early attempt is cheap and harmless.
SETTLE_TICKS=${SETTLE_TICKS:-1}
# Retry gap after a failed apply, in ticks (12 x 0.18 s ~= 2.2 s, was 2.7 s).
COOLDOWN_TICKS=${COOLDOWN_TICKS:-20}
NOTREADY_TICKS=${NOTREADY_TICKS:-6}
# v7: a notready answer from the daemon costs ~3 ms, not a JVM. Retrying on the
# next tick is free, so the view is picked up the moment it is built instead of
# waiting out the exponential backoff that only existed to protect the attach path.
NOTREADY_TICKS_DAEMON=${NOTREADY_TICKS_DAEMON:-1}
# The App-Connect hub page shares the projection surface: while CarPlay is
# alive in the background the surface stays "visible" but there is no Canvas to
# size, so an eager probe means 10 refusals/s (~5 % of one core) and a log line
# each. Probe it lazily instead; a real CarPlay entry brings the Canvas back
# within one 0.2 s window (agent: mode=notready reason=hub). 1 = every other
# tick (~5 probes/s): half of the eager rate, still <=0.2 s to notice entry.
HUB_TICKS=${HUB_TICKS:-1}
# v6.3 ESCALATION. A view can stay half-built for minutes (App-Connect sitting
# on "connecting", Canvas never appears). Retrying every NOTREADY_TICKS then
# costs one JVM per second: 1376 wasted attaches were logged on this car.
# Double the gap on every consecutive notready (4,8,16,32,40,40,... ticks,
# capped at NOTREADY_MAX ~6 s) and reset it on any success or state change.
NOTREADY_MAX=${NOTREADY_MAX:-40}
# v6.2 GRACE. Measured on this car: right after a resize the HMI re-composites
# and drops the appconnect surface for ~1.5-2 s, then brings it back. With a
# 0.55 s confirm window that absence reads as "user left", the watcher applies
# factory, the surface reappears and re-triggers full - the layout bounced
# full->factory->full every ~2 s. During the grace window after every apply,
# demand a much longer sustained change instead.
GRACE_TICKS=${GRACE_TICKS:-21}
# The visible-surface list drops the projection surface for a tick or two while
# the HMI re-composites. 3 ticks at 0.15 s ~= 0.55 s of sustained absence, half
# the old 1.2 s window. Raise FACTORY_CONFIRM_TICKS to 4-5 if tapping quickly
# between screens ever causes the layout to resize twice.
FACTORY_CONFIRM_TICKS=${FACTORY_CONFIRM_TICKS:-2}
# V2.0: CarLife unregisters and re-registers its rendering surface on every
# resolution change while its view stays on screen. Restoring the factory layout
# on such a blip is exactly what put the sidebar back over the picture, so the
# leave path now holds as long as the view tree still reports the projection,
# and only gives up holding after this many ticks (30 s) so a stale view can
# never pin the screen open forever.
MAX_HOLD_TICKS=${MAX_HOLD_TICKS:-300}
# On a clean boot the HMI right-aligns the App-Connect hub content inside its
# 1365-wide area (x=140). The page is rebuilt while the stage is still 1560 wide
# when CarPlay is left and keeps x=0, which puts its left 195 px under the dock.
# After every factory settle, re-assert the alignment a few times (1/s, 3 s) so
# a late view build is still caught; the daemon no-ops when it is already right.
HUBFIX_BURST=${HUBFIX_BURST:-1}
# A clean boot builds the desktop at factory geometry by itself, so applying it
# again is pure cost - and on a cold boot that apply blocks the loop for the
# ~21 s the agent needs to load (watch.log 22:06:37 -> 22:06:58). When the HMI
# process itself is younger than this, trust the fresh geometry, skip the apply
# and only confirm it once the daemon answers (a few seconds later, ~10 ms).
FRESH_BOOT_S=${FRESH_BOOT_S:-150}
SURFACES=${SURFACES:-appconnect,carlife,baiducarlife}

cleanup() {
  read -r opid <"$PIDF" 2>/dev/null
  [ "$opid" = "$$" ] && rm -f "$PIDF"
  exit 0
}
trap cleanup EXIT
trap cleanup INT TERM HUP
# A half-closed daemon socket must fail the write, not kill the watcher.
trap '' PIPE 2>/dev/null

# Single instance: drop every other watcher that runs this exact script.
# Match on the last argv word so a shell whose command line merely mentions
# the path (e.g. an ssh -c wrapper) is never a candidate.
for p in $(ps -eo pid,args 2>/dev/null | awk '$NF ~ /(^|\/)watch\.sh$/ {print $1}'); do
  [ "$p" = "$$" ] && continue
  [ "$p" = "$PPID" ] && continue
  kill -9 "$p" 2>/dev/null
done
echo $$ >"$PIDF"

# v6.3: centisecond monotonic timestamps. %H:%M:%S cannot resolve the sub-second
# steps this watcher now works at, so every log line also carries
# /proc/uptime (e.g. 12345.67 -> 1234567). Differences / 100 = seconds.
# v20: builtin read + parameter expansion instead of cut|tr (2 forks per call).
now_cs() {
  read -r nup _ </proc/uptime 2>/dev/null || return 1
  printf '%s' "${nup/./}"
}

# ---- daemon transport (v7) -------------------------------------------------
# One command = one builtin redirect into the mailbox + one read of the answer.
# No process is spawned and no socket is needed: bash 3.2 (this car) cannot be
# relied on for `read -t` on /dev/tcp, and the daemon already has to write the
# answer file for the attach fallback. If no answer arrives the next step is a
# normal attach, which both applies the layout and respawns the daemon.
via=""
# Seed the sequence from uptime so a watcher restart never replays a mailbox
# entry the daemon has already consumed (it ignores an unchanged file).
aseq=$(now_cs)

# status_first <prefix>: first line of $STATUS starting with <prefix>.
# v20: read + case instead of grep -m1 (fork) on a file the loop reads anyway.
status_first() {
  while IFS= read -r sfl; do
    case "$sfl" in "$1"*) printf '%s' "$sfl"; return 0 ;; esac
  done <"$STATUS" 2>/dev/null
  return 1
}

# apply_layout <action>: legacy attach path, also respawns the daemon.
apply_layout() {
  action="$1"
  pid=$(hmi_pid)
  [ -n "$pid" ] || return 1
  # Marker: the status file still holds the previous answer, and reading that
  # back made a dead attach look like a success (22:11:45 logged the old
  # mode=full for an action=factory). An attach must overwrite it.
  case "$action" in
    gap|factory) printf 'mode=attaching\n' >"$STATUS" 2>/dev/null ;;
  esac
  "$JAVA" -cp "$TOOLS:$LOADER" carplay.loader.AttachLoader \
    --pid "$pid" --agent "$AGENT" \
    --options "action=$action;gaptop=$GAPTOP;surface=${surface:-};status=$STATUS;state=$SNAP;cmd=$CMD;lock=$LOCK;port=$PORT;log=$DIR/daemon.log" >>"$DIR/attach.log" 2>&1
  # attach returns 0 even when the agent hit a missing node; treat a layout
  # status without "mode=" as a failed apply so we retry on the next tick.
  alok=""
  while IFS= read -r all; do
    case "$all" in mode=full*|mode=factory*) alok=1; break ;; esac
  done <"$STATUS" 2>/dev/null
  [ -n "$alok" ]
}

# ---- bootstrap attach, off the polling loop --------------------------------
# Spawning the daemon costs one JVM attach. Warm that is ~1 s, but a cold boot
# measured ~20 s: the HMI JVM is still loading classes, so the agent's own
# threads are only scheduled long after agentmain. Waiting for that inside the
# loop would blind the watcher for the whole time (43 s of uptime ran 21 ticks,
# see watch.log 22:06), so the bootstrap attach runs in the background and the
# loop keeps detecting; the mailbox takes over as soon as the daemon answers.
APIDF=$DIR/attach.pid

attach_busy() {
  [ -f "$APIDF" ] || return 1
  read -r apid <"$APIDF" 2>/dev/null
  [ -n "$apid" ] && [ -d "/proc/$apid" ] && return 0
  rm -f "$APIDF"
  return 1
}

attach_bg() {
  attach_busy && return 0
  # The subshell gets its own copy of every variable apply_layout touches.
  ( apply_layout "$1" >>"$DIR/attach.log" 2>&1; rm -f "$APIDF" ) &
  echo $! >"$APIDF"
}

# apply_any <action>: 0 = applied, 1 = refused (layout.status says why)
apply_any() {
  aaction="$1"
  # Never inherit the previous answer: on the attach path DLINE would otherwise
  # be the stale first line of layout3.status and land in the log line.
  DLINE=""
  if [ "$DAEMON" = "1" ]; then
    aseq=$((aseq + 1))
    # Third field = which projection surface this is. The agent needs it: the
    # App-Connect hub page is rendered in the same surface as CarPlay and must
    # not be widened (that is the 22:09 misalignment).
    printf '%s %s %s\n' "$aaction" "$aseq" "${surface:-}" >"$CMD" 2>/dev/null
    n=0
    while [ "$n" -lt 25 ]; do
      DLINE=""
      { read -r DLINE <"$STATUS"; } 2>/dev/null
      case "$DLINE" in
        *" seq=$aseq "*)
          via=daemon
          case "$DLINE" in
            mode=full*|mode=factory*) return 0 ;;
            *) return 1 ;;
          esac
          ;;
      esac
      n=$((n + 1))
      sleep 0.01
    done
    echo "$(date '+%H:%M:%S') cs=$(now_cs) mailbox_timeout action=$aaction seq=$aseq" >>"$LOG"
  fi
  via=attach
  apply_layout "$aaction"
}

# Visibility-only mailbox call (baron / baroff). It must not go through
# apply_any: that one treats anything but mode=full/factory as a failure and
# would fall back to a cold attach, which is ~20 s and completely unnecessary
# for a set_visible().
bar_cmd() {
  baction="$1"
  DLINE=""
  [ "$DAEMON" = "1" ] || return 1
  aseq=$((aseq + 1))
  printf '%s %s -\n' "$baction" "$aseq" >"$CMD" 2>/dev/null
  n=0
  while [ "$n" -lt 10 ]; do
    DRESP=""
    { DRESP=$(<"$STATUS"); } 2>/dev/null
    case "$DRESP" in
      *" seq=$aseq "*) DLINE=${DRESP%%$'\n'*}; return 0 ;;
    esac
    n=$((n + 1))
    sleep 0.01
  done
  return 1
}

hmi_pid() {
  ps -eo pid,args 2>/dev/null | grep "de.vw.mib.installation" | grep -v grep | awk '{print $1}' | head -1
}

# age of the HMI process in seconds (starttime field of /proc/<pid>/stat against
# /proc/uptime). Empty when it cannot be read, which just disables the shortcut.
# v20: builtin read + field split instead of awk (~4 ms, only on a boot check).
hmi_age() {
  [ -n "$pid" ] && read -r hstat <"/proc/$pid/stat" 2>/dev/null || return 1
  read -r hup _ </proc/uptime 2>/dev/null || return 1
  hrest=${hstat##*')'}
  set -f
  set -- $hrest
  set +f
  hst=${20}
  [ -n "$hst" ] || return 1
  hhz=$(getconf CLK_TCK 2>/dev/null) || hhz=100
  printf '%d' $(( ${hup%.*} - hst / hhz ))
}

# Ask the daemon only - never fall back to an attach. Used to find out whether
# the bootstrap attach has finished without paying its cost in the main loop.
ping_daemon() {
  aseq=$((aseq + 1))
  printf 'hubfix %s\n' "$aseq" >"$CMD" 2>/dev/null
  n=0
  while [ "$n" -lt 15 ]; do
    DLINE=""
    { read -r DLINE <"$STATUS"; } 2>/dev/null
    case "$DLINE" in
      *" seq=$aseq "*) return 0 ;;
    esac
    n=$((n + 1))
    sleep 0.01
  done
  return 1
}

# The grace windows below exist because the HMI drops the surface for ~2 s
# while it re-composites after a resize. A timer cannot tell that apart from
# the user really leaving / entering, so ask the view tree (~4 ms) and only
# fall back to the timer when the daemon cannot answer.
PLINE=""
probe_daemon() {
  [ "$DAEMON" = "1" ] || return 1
  aseq=$((aseq + 1))
  printf 'probe %s\n' "$aseq" >"$CMD" 2>/dev/null
  n=0
  while [ "$n" -lt 6 ]; do
    PLINE=""
    { read -r PLINE <"$STATUS"; } 2>/dev/null
    case "$PLINE" in
      *" seq=$aseq "*) return 0 ;;
    esac
    n=$((n + 1))
    sleep 0.01
  done
  return 1
}

rotate_log() {
  for f in "$LOG" "$DIR/attach.log"; do
    [ -f "$f" ] || continue
    size=$(wc -c <"$f" 2>/dev/null | tr -d ' ')
    [ -n "$size" ] && [ "$size" -gt 1048576 ] || continue
    tail -200 "$f" >"$f.tmp" 2>/dev/null && mv "$f.tmp" "$f"
  done
}

# foreground_surface <visible-json>: name of the first watched surface present.
# v20: three printf|grep -q pipes per tick became one case match per name.
foreground_surface() {
  fvis="$1"
  oldifs=$IFS
  IFS=,
  set -f
  set -- $SURFACES
  IFS=$oldifs
  for fname in "$@"; do
    [ -n "$fname" ] || continue
    case "$fvis" in
      *'"name":"'$fname'"'*) set +f; printf '%s' "$fname"; return 0 ;;
    esac
  done
  set +f
  return 1
}

# names_of <visible-json>: comma-separated surface names, for the detect log.
# v20: pure parameter expansion instead of printf|grep -o|cut|tr (4 forks).
names_of() {
  nv="$1"
  no=""
  while :; do
    case "$nv" in
      *'"name":"'*) nv=${nv#*'"name":"'}; no=$no${nv%%\"*}, ;;
      *) break ;;
    esac
  done
  printf '%s' "$no"
}

# A watcher restart re-decides from what is actually on screen. V12 and older
# could leave STATE=full while the App-Connect hub page was showing (the 22:09
# misalignment); trusting that file would keep the wrong geometry forever.
echo startup >"$STATE" 2>/dev/null

tick=0
force=1
settled=0
cooldown=0
absent=0
held=0
reheal=0
seen=""
dispid=""
pid=""
grace=0
nrfail=0
hubburst=$HUBFIX_BURST
bootskip=""
holdsig=""
enter_guard=0
last_factory_cs=0
scan_last=""
while true; do
  tick=$((tick + 1))
  [ $((tick % 240)) -eq 0 ] && rotate_log

  # v6.1: ps costs ~22 ms; the HMI pid only changes when the process restarts,
  # so keep it and re-scan only when /proc no longer has it.
  if [ -z "$pid" ] || [ ! -d "/proc/$pid" ]; then
    pid=$(hmi_pid)
  fi
  if [ -z "$pid" ]; then
    sleep 1
    continue
  fi
  read -r hpid <"$HPID" 2>/dev/null
  if [ "$pid" != "$hpid" ]; then
    echo "$pid" >"$HPID"
    force=1
    # A restarted HMI rebuilds its views with factory geometry: treat the old
    # state file as unknown so the shortcut below can skip the cold apply too.
    echo startup >"$STATE" 2>/dev/null
    bootskip=""
    # A new HMI process has no daemon in it: spawn one now, in the background,
    # without applying anything (a fresh HMI is already at factory geometry).
    # This is what keeps a cold boot from blocking the watcher.
    attach_bg daemon
    echo "$(date '+%H:%M:%S') cs=$(now_cs) hmi pid=$pid -> reapply daemon_bg=1" >>"$LOG"
  fi

  # v6.1: the display list never changes, so resolve the id once and reuse it.
  # One curl per tick instead of two keeps the fast loop cheap on ARM.
  if [ -z "$dispid" ]; then
    body=$(curl -s --max-time 2 "http://[::1]:49600/displaymanagement/displays/" 2>/dev/null)
    dispid=$(printf '%s' "$body" | tr '}' '\n' | grep '"name":"abt"' | grep -o '"id":"[^"]*"' | head -1 | cut -d'"' -f4)
    if [ -z "$dispid" ]; then
      sleep 1
      continue
    fi
  fi

  body=$(curl -s --max-time 2 "http://[::1]:49600/displaymanagement/displays/$dispid" 2>/dev/null)
  # v20: slice the visible list with parameter expansion instead of grep -o.
  # ${vis%%]*} keeps everything up to the first ']' (shortest suffix would cut
  # at the last one, which was the bug this replaces); a value that is not an
  # array (null) is treated as a failed read, exactly like the old grep -o miss.
  vis=""
  case "$body" in
    *'"currentVisibleSurfaces":['*)
      vis=${body#*'"currentVisibleSurfaces":['}
      vis="[${vis%%]*}]"
      ;;
  esac
  # v6.1: an empty read is a failed request, not "the projection went away".
  # At the old 0.4 s rate one bad read was harmless; at 0.15 s it would feed
  # the factory timer, so skip the tick and re-resolve the display id.
  if [ -z "$vis" ]; then
    dispid=""
    sleep "$POLL"
    continue
  fi
  surface=$(foreground_surface "$vis") && want=full || want=factory
  read -r cur <"$STATE" 2>/dev/null
  # v15 early enter: while parked on the factory/hub screen, probe the view
  # tree every other tick. The moment CARLIFE_MAIN+Canvas are ready (even if
  # the foreground surface has not flipped yet), force full right away so the
  # user does not see a half-size CarLife frame during the HMI transition.
  if [ "$want" = "factory" ] && [ "$cur" = "factory" ] && [ $((tick % 2)) -eq 0 ]; then
    nowcs=$(now_cs)
    if [ $((nowcs - last_factory_cs)) -gt 200 ]; then
      if probe_daemon; then
        if [ "$PLINE" != "$scan_last" ]; then
          echo "$(date '+%H:%M:%S') cs=$(now_cs) $PLINE" >>"$DIR/hubscan.log"
          scan_last="$PLINE"
        fi
        case "$PLINE" in
          mode=transition*ready=1*)
            echo "$(date '+%H:%M:%S') cs=$(now_cs) early_enter probe=[$PLINE]" >>"$LOG"
            enter_guard=$((tick + 80))
            ;;
        esac
      fi
    fi
  fi
  if [ "$tick" -lt "$enter_guard" ]; then want=full; fi
  # V2.6: surface stays visible on the App-Connect hub too, so when we think we
  # are full ask the view tree whether the hub page is what is actually on
  # screen; if so fall through to the normal leave/factory path at once.
  if [ "$want" = "full" ] && [ "$cur" = "full" ] && [ "$tick" -ge "$enter_guard" ] && probe_daemon; then
    case "$PLINE" in
      *reason=hub*) want=factory; surface="" ;;
    esac
  fi

  # Just booted (or the HMI just restarted): the desktop is already factory, so
  # do not pay a cold attach for a no-op. Confirm it once the daemon is up.
  if [ "$cur" = "startup" ] && [ "$want" = "factory" ] && [ -z "$bootskip" ]; then
    bage=$(hmi_age)
    if [ -n "$bage" ] && [ "$bage" -lt "$FRESH_BOOT_S" ]; then
      bootskip=1
      echo factory >"$STATE"
      cur=factory
      force=0
      hubburst=0
      echo "$(date '+%H:%M:%S') cs=$(now_cs) boot_skip age=${bage}s tick=$tick" >>"$LOG"
    fi
  fi

  # A projection surface that has only just appeared belongs to a view the HMI
  # is still building. Resizing it at that instant can make the HMI drop the
  # screen it just opened, so wait for it to stay visible for a few ticks.
  # A surface that comes back after a hold means the HMI rebuilt the
  # projection view while we were keeping the wide layout (climate overlay
  # closing, CarLife switching resolution).  The rebuild resets the
  # intermediate container to the factory width and clips the right edge, so
  # re-apply now instead of waiting for the periodic enforce.
  if [ "$want" = "full" ] && [ "$held" -gt 0 ]; then
    reheal=$REHEAL_TICKS
    echo "$(date '+%H:%M:%S') cs=$(now_cs) back_from_hold held=$held tick=$tick" >>"$LOG"
  fi
  if [ "$want" = "full" ]; then
    settled=$((settled + 1))
    absent=0
    held=0
  else
    settled=0
    absent=$((absent + 1))
  fi
  if [ "$want" != "$seen" ]; then
    # cs is the moment this watcher first saw the new state: the earliest
    # observable point of "user opened / left the projection view".
    echo "$(date '+%s') cs=$(now_cs) $want tick=$tick surface=${surface:--} vis=$(names_of "$vis")" >>"$DIR/detect.log"
    nrfail=0
  fi
  seen=$want
  settle=$SETTLE_TICKS
  conf=$FACTORY_CONFIRM_TICKS
  if [ "$tick" -lt "$grace" ]; then
    settle=$GRACE_TICKS
    conf=$GRACE_TICKS
  fi
  if [ "$want" = "full" ] && [ "$settled" -lt "$settle" ] && [ "$cur" != "full" ]; then
    # v20: case on the probe answer instead of piping it through grep -q.
    ergo=0
    if probe_daemon; then
      case "$PLINE" in
        *ready=1*) ergo=1 ;;
      esac
    fi
    if [ "$ergo" = "1" ]; then
      echo "$(date '+%H:%M:%S') cs=$(now_cs) enter_fast settled=$settled settle=$settle probe=[$PLINE]" >>"$LOG"
      settled=$settle
    else
      sleep "$POLL"
      continue
    fi
  fi
  # Leaving the projection: keep the full layout until the surface has really
  # stayed away, otherwise a one-tick flicker resizes the screen twice.
  if [ "$want" = "factory" ] && [ "$cur" = "full" ] && [ "$absent" -lt "$conf" ]; then
    sig=$(names_of "$vis")
    if [ "$sig" != "$holdsig" ]; then
      echo "$(date '+%H:%M:%S') cs=$(now_cs) hold absent=$absent conf=$conf grace=$([ "$tick" -lt "$grace" ] && echo yes || echo no) vis=[$sig]" >>"$DIR/hold.log"
      holdsig=$sig
    fi
    # The view tree decides: carplay=0 means the projection view is really
    # gone (carlife, back to hub), only its surface is late. carplay=1 means
    # the HMI is still re-compositing the same CarPlay view - keep holding.
    if probe_daemon; then
      case "$PLINE" in
        *carplay=0*)
          echo "$(date '+%H:%M:%S') cs=$(now_cs) leave_fast absent=$absent conf=$conf probe=[$PLINE]" >>"$LOG"
          absent=$conf
          ;;
        *carplay=1*)
          # Surface blip, view still on screen (CarLife re-registering at a new
          # resolution, or the HMI re-compositing): stay wide instead of
          # resizing twice. Bounded, so a stale view cannot pin it open.
          held=$((held + 1))
          if [ "$held" -le "$MAX_HOLD_TICKS" ]; then
            absent=0
            [ $((held % 50)) -eq 1 ] && echo "$(date '+%H:%M:%S') cs=$(now_cs) hold_view held=$held probe=[$PLINE]" >>"$LOG"
          fi
          # A full-screen overlay (climate / menu / assist / mode) hides the
          # stage and puts its own 1365-wide screen on top. Its close "X" lives
          # in the 195 px side bar we hide for full screen, so show only that
          # bar while the stage is hidden - the projection stays 1560.
          case "$PLINE" in
            *stage=0*bar=0*)
              if [ "$BARON" = "1" ] && [ $((held % 5)) -eq 1 ] && bar_cmd baron; then
                echo "$(date '+%H:%M:%S') cs=$(now_cs) bar_on held=$held ans=[$DLINE]" >>"$LOG"
              fi
              ;;
          esac
          ;;
      esac
    fi
    if [ "$absent" -lt "$conf" ]; then
      sleep "$POLL"
      continue
    fi
  fi

  # Force only means "re-verify after the HMI restarted". If the state file and
  # the display already agree on factory there is nothing to apply: a fresh
  # HMI comes up with factory geometry, so applying it is a wasted JVM.
  if [ "$force" = "1" ] && [ "$cur" = "factory" ] && [ "$want" = "factory" ]; then
    force=0
  fi
  # Re-align the hub page for a few seconds after every factory settle.
  if [ "$want" = "factory" ] && [ "$cur" = "factory" ] && [ "$hubburst" -gt 0 ] \
     && [ $((tick % 10)) -eq 0 ]; then
    apply_any hubfix
    hubburst=$((hubburst - 1))
    sleep "$POLL"
    continue
  fi

  # Boot shortcut: wait for the background attach, then confirm/restore the
  # geometry through the daemon (~10 ms) instead of blocking on a cold attach.
  if [ "$bootskip" = "1" ]; then
    bage=$(hmi_age)
    if [ -z "$bage" ] || [ "$bage" -gt $((FRESH_BOOT_S + 120)) ] || [ "$want" != "factory" ]; then
      bootskip=0
    elif [ $((tick % 10)) -eq 0 ] && ping_daemon; then
      if apply_any factory; then
        echo factory >"$STATE"
        hubburst=$HUBFIX_BURST
        echo "$(date '+%H:%M:%S') cs=$(now_cs) boot_confirm age=${bage}s via=$via ${DLINE:+$DLINE}" >>"$LOG"
        force=0
      fi
      bootskip=0
    fi
  fi

  need=0
  if [ "$force" = "1" ] || [ "$cur" != "$want" ]; then
    need=1
  elif [ "$want" = "full" ] && [ "$cur" = "full" ] && [ "$reheal" -gt 0 ]; then
    need=1
  elif [ "$want" = "full" ] && [ $((tick % ENFORCE_EVERY)) -eq 0 ]; then
    need=1
  fi
  # A bootstrap attach is in flight: let it finish, the mailbox will answer.
  attach_busy && [ "$force" != "1" ] && need=0
  # Every attempt costs one JVM, so a view that is not ready yet must not be
  # retried on every tick: back off after a failure.
  if [ "$need" = "1" ] && [ "$tick" -lt "$cooldown" ]; then
    need=0
  fi

  if [ "$need" = "1" ]; then
    if [ "$want" = "full" ]; then act=gap; else act=factory; fi
    if apply_any "$act"; then
      echo "$want" >"$STATE"
      [ "$act" = "factory" ] && hubburst=$HUBFIX_BURST
      [ "$act" = "factory" ] && last_factory_cs=$(now_cs)
      # v13: 正常退出后再进 CarLife 不再等 GRACE_TICKS（21 拍≈2s），只有
      # 强制/HMI 重启后的第一次应用才用宽窗口。
      [ "$force" = "1" ] && grace=$((tick + GRACE_TICKS))
      echo "$(date '+%H:%M:%S') cs=$(now_cs) $want tick=$tick surface=${surface:--} force=$force via=$via ${DLINE:+$DLINE}" >>"$LOG"
      force=0
      reheal=0
      cooldown=0
      nrfail=0
    else
      [ "$reheal" -gt 0 ] && reheal=$((reheal - 1))
      # $STATUS, not the pre-v12 name: reading layout.status reported a stale
      # mode=full for a failed apply and hid the real reason.
      mode=$(status_first 'mode=')
      [ -n "$mode" ] || mode=$(status_first 'fatal=')
      quiet=0
      case "$mode" in
        mode=notready*reason=hub*)
          # Hub page, CarPlay session alive behind it: nothing to size.
          reheal=0
          if [ "$cur" != "factory" ]; then
            if apply_any factory; then echo factory >"$STATE"; hubburst=$HUBFIX_BURST; fi
            back=$NOTREADY_TICKS_DAEMON
          else
            back=$HUB_TICKS
          fi
          quiet=1
          ;;
        mode=notready*reason=nocarplay*)
          # The projection surface is up but CarPlay is not on screen: this is
          reheal=0
          # the App-Connect hub page. Widening it shifts its 1365-wide content
          # under the sidebar, so put the factory geometry back - a watcher
          # restart starts from "startup", and an older build may have left the
          # screen widened - then retry every tick so entering CarPlay is still
          # detected within one POLL.
          if [ "$cur" != "factory" ]; then
            # factory now also right-aligns the hub page's content view (V17).
            if apply_any factory; then echo factory >"$STATE"; hubburst=$HUBFIX_BURST; fi
            echo "$(date '+%H:%M:%S') cs=$(now_cs) hub_restore from=${cur:--} result=$(status_first 'mode=')" >>"$LOG"
          else
            # Geometry is factory; the content view may still carry the wide
            # x=0. The settle burst below re-aligns it (V17 hubfix).
            if [ $((tick % 300)) -eq 0 ]; then
              echo "$(date '+%H:%M:%S') cs=$(now_cs) hub_wait tick=$tick surface=${surface:--}" >>"$LOG"
            fi
          fi
          quiet=1
          back=$NOTREADY_TICKS_DAEMON
          ;;
        mode=overlay*)
          # A climate / menu / assist / mode overlay covers the projection and
          # the agent is holding the side bar on for its close "X". Applying the
          # widened layout here would hide that bar again, so never retry while
          # it lasts; the agent re-applies full by itself when the stage returns.
          reheal=0
          quiet=1
          back=$NOTREADY_TICKS_DAEMON
          ;;
        mode=notready*)
          if [ "$via" = "daemon" ]; then
            # ~3 ms per attempt: no JVM to protect, retry on the next tick.
            back=$NOTREADY_TICKS_DAEMON
            nrfail=0
          else
            nrfail=$((nrfail + 1))
            back=$NOTREADY_TICKS
            i=1
            while [ "$i" -lt "$nrfail" ] && [ "$back" -lt "$NOTREADY_MAX" ]; do
              back=$((back * 2))
              i=$((i + 1))
            done
            [ "$back" -gt "$NOTREADY_MAX" ] && back=$NOTREADY_MAX
          fi
          ;;
        *) back=$COOLDOWN_TICKS ;;
      esac
      [ "$quiet" = "1" ] || echo "$(date '+%H:%M:%S') cs=$(now_cs) apply-failed#$nrfail want=$want via=$via tick=$tick ${mode:-no-status} retry_in=$back" >>"$LOG"
      cooldown=$((tick + back))
    fi
  fi
  sleep "$POLL"
done
