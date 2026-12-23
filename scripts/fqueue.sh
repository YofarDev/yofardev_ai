# shellcheck shell=bash
# =============================================================================
# fqueue.sh — machine-wide queue for heavy Flutter runs (sourced, not run).
#
# Several projects (and several agents) running `flutter test`/`flutter
# analyze` at once each start a pool of test processes and an analyzer; the
# machine thrashes and every run gets slower. ftest.sh, fverify.sh and the
# optional `flutter` PATH shim source this file and hold a machine-wide slot
# while they run. The lock lives in the user's cache directory, NOT in the
# project, so it is shared by every project on the machine.
#
# Three lanes, so a one-file check never waits behind another project's full
# suite, nor behind an hour of store captures on a simulator:
#   heavy   full suites, fverify, flutter analyze
#   light   test runs scoped to explicit paths
#   device  test runs on a simulator, an emulator or a phone (one at a time)
#
#   fqueue_acquire "<label>" [heavy|light|device]  # blocks until a slot is free
#   fqueue_is_device_run <flutter test args...>    # status 0: use the device lane
#   fqueue_nice <command...>                       # runs it niced, as the slot's child
#
# Order: first come, first served. A waiting run keeps a ticket file
# (<lane>-wait-<time>-<pid>) and refreshes it at every poll. A ticket whose run
# is dead is removed; one not refreshed for 30 s (a frozen run) is passed over
# until it moves again.
#
# How many at once: one run per lane is always allowed. The light lane
# opens up to two extra slots (FQUEUE_LIGHT_MAX below; FQUEUE_HEAVY_MAX is 1) while
# the machine has memory and CPU to spare, 20 s apart so that the last run's
# real use shows first. When the machine's state cannot be read: no extra slot.
# Two runs of one project folder never share a lane (they share build files);
# the runs behind the one that waits for its own folder go first.
#
# Environment:
#   FORGE_QUEUE=0              disable queueing (CI runners do not need it)
#   FORGE_QUEUE_SLOTS=N        exactly N concurrent heavy runs, whatever the load
#   FORGE_QUEUE_LIGHT_SLOTS=N  the same for light runs
#   FORGE_QUEUE_DEVICE_SLOTS=N the same for device runs (default 1)
#   FORGE_QUEUE_DIR=<dir>      lock directory
#                              (default ${XDG_CACHE_HOME:-~/.cache}/flutterforge/test-queue)
#   FORGE_NICE=N               niceness for queued commands (default 10; 0 = off)
#   FORGE_QUEUE_MACHINE        "<free MB> <1 = no memory pressure> <load> <cpus>",
#                              instead of reading the machine (tests)
#
# A slot records its holder pid and the pid of the command it runs. It is
# reclaimed only when BOTH are gone, so a hard-killed script whose `flutter
# test` is still running keeps its slot until that run ends. A pid that the
# system has given to a later process counts as gone. A process whose parent
# holds a slot (FQUEUE_HELD=1 in its environment) does not queue again, so
# nesting never deadlocks; it records itself in the parent's slot
# (FQUEUE_HELD_SLOT) while it runs. Bash 3.2 compatible (macOS stock bash).
# =============================================================================

FQUEUE_SLOT_DIR=""
FQUEUE_TICKET=""

# Most runs at once in a lane when no slot count is given, and what an extra one
# needs: free memory in MB, and CPUs left above the load average.
# Measured on a 10-core, 16 GB Mac. Full runs of an app with 1,780 tests: one took
# 91 s and 3 GB; two at once took 311 s and failed frame-time tests that pass
# alone. So: one. Runs of a 17-file folder, 1.6 to 2.2 GB each: 19 s alone, 30 s
# for two at once, 41 s for three.
FQUEUE_HEAVY_MAX=1
FQUEUE_HEAVY_FREE_MB=9000
FQUEUE_HEAVY_FREE_CPUS=6
FQUEUE_LIGHT_MAX=3
FQUEUE_LIGHT_FREE_MB=6000
FQUEUE_LIGHT_FREE_CPUS=4
FQUEUE_EXTRA_EVERY=20 # seconds since the last run started, in any lane
FQUEUE_TICKET_TTL=30  # seconds without a refresh before a ticket is passed over

# Stops the slot's running command (if any) and frees the slot.
fqueue_release() {
  _fqueue_drop_ticket
  if [ -n "$FQUEUE_SLOT_DIR" ]; then
    local child
    child="$(_fqueue_first_line "$FQUEUE_SLOT_DIR/child")"
    if _fqueue_running "$FQUEUE_SLOT_DIR/child"; then
      kill -TERM "$child" 2>/dev/null || true
    fi
    rm -rf "$FQUEUE_SLOT_DIR"
    FQUEUE_SLOT_DIR=""
    unset FQUEUE_HELD FQUEUE_HELD_SLOT FQUEUE_HELD_PID
  fi
}

_fqueue_first_line() {
  if [ -f "$1" ]; then
    sed -n '1p' "$1" 2>/dev/null || true
  fi
}

_fqueue_alive() {
  [ -n "$1" ] && kill -0 "$1" 2>/dev/null
}

# Seconds since a file was written; empty when unknown.
_fqueue_file_age() {
  local written
  written="$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || true)"
  case "$written" in ''|*[!0-9]*) return 0 ;; esac
  echo $(($(date +%s) - written))
}

# Seconds since a process started, from ps's [[days-]hours:]minutes:seconds.
_fqueue_process_age() {
  (env LC_ALL=C ps -o etime= -p "$1" 2>/dev/null || true) | awk '
    /[0-9]:[0-9]/ {
      gsub(/[ \t]/, ""); gsub(/-/, ":"); n = split($0, t, ":")
      print t[n] + 60 * t[n - 1] + (n > 2 ? 3600 * t[n - 2] : 0) + (n > 3 ? 86400 * t[n - 3] : 0)
    }'
}

# Status 0 while the process named in pid file "$1" runs. A process that
# started well after the file was written only has the same number: the real one
# is gone.
_fqueue_running() {
  local pid file_age process_age
  pid="$(_fqueue_first_line "$1")"
  _fqueue_alive "$pid" || return 1
  file_age="$(_fqueue_file_age "$1")"
  process_age="$(_fqueue_process_age "$pid")"
  if [ -z "$file_age" ] || [ -z "$process_age" ]; then
    return 0
  fi
  [ $((process_age + 60)) -ge "$file_age" ]
}

# Removes a slot whose holder and command are both gone (status 0 when it
# did). A slot with no owner file yet is either being created right now or
# was abandoned between mkdir and the write; only the latter (older than a
# minute) goes.
_fqueue_reclaim_if_stale() {
  local slot="$1" pid
  pid="$(_fqueue_first_line "$slot/owner")"
  if [ -z "$pid" ]; then
    if [ -n "$(find "$slot" -maxdepth 0 -mmin +1 2>/dev/null || true)" ]; then
      rm -rf "$slot"
      return 0
    fi
    return 1
  fi
  if _fqueue_running "$slot/owner" || _fqueue_running "$slot/child"; then
    return 1
  fi
  # Re-check right before removing: never remove a slot re-taken meanwhile.
  if [ "$(_fqueue_first_line "$slot/owner")" = "$pid" ]; then
    rm -rf "$slot"
    return 0
  fi
  return 1
}

# Status 0 when these `flutter test` arguments run on a device rather than in
# the host's test process: a named device, or files of integration_test/.
fqueue_is_device_run() {
  local arg previous="" device=""
  for arg in "$@"; do
    case "$previous" in
      -d|--device-id) device="$arg" ;;
      *)
        case "$arg" in
          --device-id=*) device="${arg#--device-id=}" ;;
          --*|-d) ;;
          -d*) device="${arg#-d}" ;;
          integration_test|integration_test/*|*/integration_test|*/integration_test/*)
            device="${device:-default}" ;;
        esac
        ;;
    esac
    previous="$arg"
  done
  [ -n "$device" ] && [ "$device" != "flutter-tester" ]
}

# The project folder a run belongs to: the nearest one with a pubspec.yaml.
_fqueue_root() {
  local dir
  dir="$(cd "$1" 2>/dev/null && pwd -P || true)"
  [ -n "$dir" ] || { printf '%s\n' "$1"; return 0; }
  local top="$dir"
  while [ -n "$top" ] && [ "$top" != "/" ]; do
    if [ -f "$top/pubspec.yaml" ]; then
      printf '%s\n' "$top"
      return 0
    fi
    top="${top%/*}"
  done
  printf '%s\n' "$dir"
}

_fqueue_drop_ticket() {
  if [ -n "$FQUEUE_TICKET" ]; then
    rm -f "$FQUEUE_TICKET"
    FQUEUE_TICKET=""
  fi
}

# Status 0 when a run of project folder "$3" holds a slot of lane "$2".
_fqueue_folder_busy() {
  local owner held
  for owner in "$1/$2-slot-"*/owner; do
    [ -f "$owner" ] || continue
    held="$(sed -n '2p' "$owner" 2>/dev/null || true)"
    if [ -n "$held" ] && [ "$(_fqueue_root "$held")" = "$3" ]; then
      return 0
    fi
  done
  return 1
}

# Status 0 when no eligible run came before this one for slot number "$3" of
# lane "$2". "$4" is true when this run opens extra slots by itself. A ticket
# holds the run's folder, its slot count and that same flag.
_fqueue_is_first() {
  local dir="$1" lane="$2" index="$3" automatic="$4" ticket pid age count other
  for ticket in "$dir/$lane-wait-"*; do
    [ "$ticket" != "$FQUEUE_TICKET" ] || return 0
    [ -f "$ticket" ] || continue
    pid="${ticket##*-}"
    if ! _fqueue_alive "$pid"; then
      rm -f "$ticket"
      continue
    fi
    age="$(_fqueue_file_age "$ticket")"
    if [ -z "$age" ] || [ "$age" -gt "$FQUEUE_TICKET_TTL" ]; then
      # Long gone, its pid reused; a run that is only frozen writes it again.
      if [ "${age:-0}" -gt 600 ]; then rm -f "$ticket"; fi
      continue
    fi
    count="$(sed -n '2p' "$ticket" 2>/dev/null || true)"
    other="$(sed -n '3p' "$ticket" 2>/dev/null || true)"
    case "$count" in ''|*[!0-9]*) count=1 ;; esac
    if [ "$count" -le "$index" ]; then
      continue # it never takes this slot
    fi
    if [ "$other" = true ]; then
      # It may be waiting for memory, which a fixed slot count does not.
      if [ "$index" -gt 0 ] && [ "$automatic" = false ]; then continue; fi
      if _fqueue_folder_busy "$dir" "$lane" "$(_fqueue_first_line "$ticket")"; then continue; fi
    fi
    return 1
  done
  return 0
}

# "<free MB> <1 = no memory pressure> <load average> <cpus>"; empty or
# incomplete when unknown.
_fqueue_machine() {
  if [ -n "${FORGE_QUEUE_MACHINE:-}" ]; then
    printf '%s\n' "$FORGE_QUEUE_MACHINE"
  elif [ -r /proc/meminfo ]; then
    printf '%s 1 %s %s\n' \
      "$(awk '/^MemAvailable:/ { print int($2 / 1024) }' /proc/meminfo 2>/dev/null || true)" \
      "$(cut -d' ' -f1 /proc/loadavg 2>/dev/null || true)" \
      "$(getconf _NPROCESSORS_ONLN 2>/dev/null || true)"
  else
    (env LC_ALL=C sysctl kern.memorystatus_level kern.memorystatus_vm_pressure_level \
      hw.memsize vm.loadavg hw.ncpu 2>/dev/null || true) | awk '
      /^kern.memorystatus_level:/ { level = $2 }
      /^kern.memorystatus_vm_pressure_level:/ { calm = $2 == 1 ? 1 : 0 }
      /^hw.memsize:/ { mb = $2 / 1048576 }
      /^vm.loadavg:/ { load = $3 }
      /^hw.ncpu:/ { cpus = $2 }
      END { if (level != "" && mb != "" && load != "") print int(mb * level / 100), calm + 0, load, cpus }'
  fi
}

# Status 0 when lane "$2" may open an extra slot now.
_fqueue_room() {
  local dir="$1" lane="$2" owner age need_mb need_cpus
  if [ "$lane" = light ]; then
    need_mb="$FQUEUE_LIGHT_FREE_MB" need_cpus="$FQUEUE_LIGHT_FREE_CPUS"
  else
    need_mb="$FQUEUE_HEAVY_FREE_MB" need_cpus="$FQUEUE_HEAVY_FREE_CPUS"
  fi
  for owner in "$dir/"*-slot-*/owner; do
    [ -f "$owner" ] || continue
    age="$(_fqueue_file_age "$owner")"
    if [ -z "$age" ] || [ "$age" -lt "$FQUEUE_EXTRA_EVERY" ]; then
      return 1
    fi
  done
  _fqueue_machine | awk -v mb="$need_mb" -v cpus="$need_cpus" '
    NR == 1 { ok = NF == 4 && $1 >= mb + 0 && $2 == 1 && $4 - $3 >= cpus + 0 }
    END { exit ok ? 0 : 1 }'
}

# "<folder> <label> for 12 min" of the first run that holds a slot of the lane.
_fqueue_holder() {
  local owner age
  for owner in "$1/$2-slot-"*/owner; do
    [ -f "$owner" ] || continue
    age="$(_fqueue_file_age "$owner")"
    printf '%sfor %s min\n' "$( (sed -n '2p;3p' "$owner" 2>/dev/null || true) | tr '\n' ' ')" "$((${age:-0} / 60))"
    return 0
  done
}

fqueue_acquire() {
  local label="${1:-flutter}" lane="${2:-heavy}"
  if [ "${FORGE_QUEUE:-1}" = "0" ] || [ "${FQUEUE_HELD:-0}" = "1" ]; then
    return 0
  fi
  local dir="${FORGE_QUEUE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/flutterforge/test-queue}"
  local slots automatic=false
  case "$lane" in
    light) slots="${FORGE_QUEUE_LIGHT_SLOTS:-}" ;;
    device) slots="${FORGE_QUEUE_DEVICE_SLOTS:-1}" ;;
    *) lane="heavy"; slots="${FORGE_QUEUE_SLOTS:-}" ;;
  esac
  if [ -z "$slots" ]; then
    automatic=true
    if [ "$lane" = light ]; then slots="$FQUEUE_LIGHT_MAX"; else slots="$FQUEUE_HEAVY_MAX"; fi
  fi
  case "$slots" in *[!0-9]*|0) slots=1 ;; esac
  if ! mkdir -p "$dir" 2>/dev/null; then
    echo "[queue] cannot create $dir — running without the queue." >&2
    return 0
  fi

  local waited=0 announced=false i slot holder folder
  folder="$(_fqueue_root "$PWD")"
  trap 'fqueue_release' EXIT
  trap 'fqueue_release; exit 130' INT
  trap 'fqueue_release; exit 143' TERM
  FQUEUE_TICKET="$dir/$lane-wait-$(date +%s)-$$"
  while :; do
    # Rewritten at every poll: the file's time says that this run still waits.
    { printf '%s\n%s\n%s\n' "$folder" "$slots" "$automatic" > "$FQUEUE_TICKET"; } 2>/dev/null || true
    for slot in "$dir/$lane-slot-"*; do
      if [ -d "$slot" ]; then _fqueue_reclaim_if_stale "$slot" || true; fi
    done
    i=0
    if [ "$automatic" = true ] && _fqueue_folder_busy "$dir" "$lane" "$folder"; then
      i="$slots"
    fi
    while [ "$i" -lt "$slots" ]; do
      slot="$dir/$lane-slot-$i"
      if [ ! -d "$slot" ] && _fqueue_is_first "$dir" "$lane" "$i" "$automatic" \
        && { [ "$i" -eq 0 ] || [ "$automatic" = false ] || _fqueue_room "$dir" "$lane"; } \
        && mkdir "$slot" 2>/dev/null; then
        FQUEUE_SLOT_DIR="$slot"
        printf '%s\n%s\n%s\n' "$$" "$PWD" "$label" > "$slot/owner"
        # Only now: the next in line must see this run's folder.
        _fqueue_drop_ticket
        export FQUEUE_HELD=1 FQUEUE_HELD_SLOT="$slot" FQUEUE_HELD_PID="$$"
        if [ "$announced" = true ]; then
          echo "[queue] slot acquired after ${waited}s."
        fi
        return 0
      fi
      i=$((i + 1))
    done
    if [ "$announced" = false ]; then
      holder="$(_fqueue_holder "$dir" "$lane")"
      echo "[queue] another $lane Flutter run is in progress${holder:+ ($holder)}; waiting for a free slot. This is normal: do not kill or retry this command."
      announced=true
    elif [ $((waited % 60)) -eq 0 ]; then
      holder="$(_fqueue_holder "$dir" "$lane")"
      echo "[queue] still waiting (${waited}s)...${holder:+ behind $holder}"
    fi
    sleep 2
    waited=$((waited + 2))
  done
}

# Runs "$@" at reduced CPU priority. Inside a held slot the command runs as a
# recorded child (so the slot outlives a killed holder while it still runs)
# and is stopped when the holder is interrupted. In a script started by the
# holder (fverify.sh runs ftest.sh), the script itself is recorded.
fqueue_nice() {
  local level="${FORGE_NICE:-10}"
  local -a runner=()
  if [ "$level" != "0" ] && command -v nice >/dev/null 2>&1; then
    runner=(nice -n "$level")
  fi
  local status=0
  if [ -z "$FQUEUE_SLOT_DIR" ]; then
    local held="${FQUEUE_HELD_SLOT:-}" recorded=false
    if [ -n "$held" ] && [ "$(_fqueue_first_line "$held/owner")" = "${FQUEUE_HELD_PID:-}" ] \
      && ! _fqueue_running "$held/child"; then
      { printf '%s\n' "$$" > "$held/child"; } 2>/dev/null && recorded=true
    fi
    "${runner[@]+"${runner[@]}"}" "$@" || status=$?
    if [ "$recorded" = true ] && [ "$(_fqueue_first_line "$held/child")" = "$$" ]; then
      rm -f "$held/child"
    fi
    return "$status"
  fi
  "${runner[@]+"${runner[@]}"}" "$@" < /dev/null &
  local child=$!
  printf '%s\n' "$child" > "$FQUEUE_SLOT_DIR/child"
  wait "$child" || status=$?
  rm -f "$FQUEUE_SLOT_DIR/child"
  return "$status"
}
