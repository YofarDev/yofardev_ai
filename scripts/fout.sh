# shellcheck shell=bash
# =============================================================================
# fout.sh — output convention for FlutterForge tools (sourced, not run).
#
# One line on success, a short bounded block on failure, the full tool output
# in a per-run log. See docs/maintaining.md "Script output".
#
#   . "$SCRIPT_DIR/fout.sh"
#   fout_init FCODEGEN "$APP_ROOT"     # log path, start time, prunes old logs
#   fout_step deps flutter pub get     # output goes to the log (live with
#                                      # FOUT_VERBOSE=1); returns the status
#   fout_fail deps "fix pubspec.yaml, then ./scripts/fcodegen.sh" fout_extract_tail 20
#   fout_ok steps=deps,l10n,models     # FCODEGEN ok steps=... duration=3.2s
#   fout_verdict failed tests=2 log=.. # FTEST failed tests=2 duration=.. log=..
#                                      # (tools that stream their output)
#
# fout_fail prints on stderr and exits 1:
#   FCODEGEN failed step=<step>
#   <at most 30 lines chosen by the extractor, project-relative paths>
#   Next: <command or edit>
#   Log: <path>
#
# Extractors read the output of the step that just ran. Built in:
#   fout_extract_tail [N]        last N lines (default 20)
#   fout_extract_grep REGEX [N]  matching lines (at most N, default 30); the
#                                last 20 lines when nothing matches
#
# Logs: <root>/.dart_tool/flutterforge/logs/<tool>-<YYYYmmdd-HHMMSS>-<pid>.log,
# one per run; each run keeps the 10 newest logs of its own tool.
# History: each run of ftest.sh and fverify.sh also adds one line to a file shared
# by every app on this machine (_fout_record below).
# Colours only on a terminal, never with NO_COLOR. Bash 3.2 compatible.
# =============================================================================

FOUT_NAME=""
FOUT_ROOT=""
FOUT_LOG=""
FOUT_STEP_OUT=""
FOUT_VERBOSE="${FOUT_VERBOSE:-0}"
FOUT_START=""
FOUT_KEEP_LOGS=10
FOUT_SCOPE=""      # full, paths or options: what ftest.sh or fverify.sh was asked to test

FOUT_RED=''; FOUT_GREEN=''; FOUT_NC=''
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  FOUT_RED='\033[0;31m'; FOUT_GREEN='\033[0;32m'; FOUT_NC='\033[0m'
fi

_fout_now() {
  if command -v perl >/dev/null 2>&1; then
    perl -MTime::HiRes=time -e 'printf "%.3f", time' 2>/dev/null && return 0
  fi
  date +%s
}

fout_init() {
  FOUT_NAME="$1"
  FOUT_ROOT="$2"
  FOUT_CALLER_DIR="${FOUT_CALLER_DIR:-$PWD}"
  local tool dir
  tool="$(printf '%s' "$FOUT_NAME" | tr '[:upper:]' '[:lower:]')"
  dir="$FOUT_ROOT/.dart_tool/flutterforge/logs"
  mkdir -p "$dir"
  FOUT_LOG="$dir/$tool-$(date +%Y%m%d-%H%M%S)-$$.log"
  : > "$FOUT_LOG"
  FOUT_STEP_OUT="$FOUT_LOG.step"
  FOUT_START="$(_fout_now)"
  # Keep the newest FOUT_KEEP_LOGS logs of this tool (this run's included).
  local old
  old="$(ls -1t "$dir/$tool-"*.log 2>/dev/null | tail -n +$((FOUT_KEEP_LOGS + 1)) || true)"
  if [ -n "$old" ]; then
    printf '%s\n' "$old" | while IFS= read -r f; do rm -f "$f"; done
  fi
}

# fout_step <name> <command...>: runs the command from the current directory,
# output into the log (and live with FOUT_VERBOSE=1). Returns its status.
fout_step() {
  local name="$1" status=0
  shift
  {
    printf '== step %s: %s\n' "$name" "$*"
  } >> "$FOUT_LOG"
  : > "$FOUT_STEP_OUT"
  if [ "$FOUT_VERBOSE" = "1" ]; then
    "$@" 2>&1 | tee "$FOUT_STEP_OUT"
    status="${PIPESTATUS[0]}"
  else
    "$@" > "$FOUT_STEP_OUT" 2>&1 || status=$?
  fi
  cat "$FOUT_STEP_OUT" >> "$FOUT_LOG"
  printf '== exit %s\n' "$status" >> "$FOUT_LOG"
  return "$status"
}

fout_extract_tail() {
  tail -n "${1:-20}" "$FOUT_STEP_OUT" 2>/dev/null || true
}

fout_extract_grep() {
  local out
  out="$(grep -E "$1" "$FOUT_STEP_OUT" 2>/dev/null | head -n "${2:-30}" || true)"
  if [ -n "$out" ]; then
    printf '%s\n' "$out"
  else
    tail -n 20 "$FOUT_STEP_OUT" 2>/dev/null || true
  fi
}

# fout_fail <step> <next> [extractor [extractor args...]]  (exits 1)
fout_fail() {
  local step="$1" next="$2" extractor="${3:-fout_extract_tail}"
  shift 3 2>/dev/null || shift $#
  {
    printf '%b%s failed step=%s%b\n' "$FOUT_RED" "$FOUT_NAME" "$step" "$FOUT_NC"
    "$extractor" "$@" | head -n 30 | sed "s#$FOUT_ROOT/##g"
    printf 'Next: %s\n' "$next"
    printf 'Log: %s\n' "$FOUT_LOG"
  } >&2
  rm -f "$FOUT_STEP_OUT"
  exit 1
}

_fout_duration() {
  awk -v s="$FOUT_START" -v e="$(_fout_now)" 'BEGIN { printf "%.1fs", e - s }'
}

# Run history: one JSON line per run of ftest.sh or fverify.sh, whoever starts it,
# in ~/.cache/flutterforge/runs.jsonl (FORGE_RUNS_FILE sends it elsewhere,
# /dev/null turns it off). Names and numbers only, never output. Written before the
# verdict, because nothing may follow it, and in a subshell that cannot fail: a
# line that cannot be written changes neither the output nor the exit code.
_fout_record() { # ok|failed <summary> <duration>
  case "$FOUT_NAME" in
    FVERIFY) ;;
    FTEST) [ "${FORGE_FTEST_NESTED:-0}" != 1 ] || return 0 ;; # fverify's own line covers it
    *) return 0 ;;
  esac
  ( _fout_record_line "$@" ) > /dev/null 2>&1 < /dev/null || true
}

_fout_record_line() {
  local result="$1" file app common ts tool template="" agent=unknown extra="" line word
  set -f # the summary is split into words, never matched against files
  file="${FORGE_RUNS_FILE:-${XDG_CACHE_HOME:-$HOME/.cache}/flutterforge/runs.jsonl}"
  case "$file" in */*) [ -d "${file%/*}" ] || mkdir -p "${file%/*}" ;; esac

  for word in $2; do
    case "$word" in
      interrupted) result=interrupted ;;
      already-passed=*) result=already-passed ;;
      steps=*[!a-z,]*) ;;
      steps=?*) extra="$extra,\"steps\":\"${word#*=}\"" ;;
      tests=*[!0-9]*|skipped=*[!0-9]*|exit=*[!0-9]*) ;;
      tests=?*|skipped=?*|exit=?*) extra="$extra,\"${word%%=*}\":${word#*=}" ;;
    esac
  done
  [ -z "$FOUT_SCOPE" ] || extra="$extra,\"scope\":\"$FOUT_SCOPE\""

  # The main repository's folder, from any of its worktrees. git is asked only when
  # .git does not tell (an app deeper in its repository, a submodule).
  app="$FOUT_ROOT"
  common=""
  if [ -d "$FOUT_ROOT/.git" ]; then
    common="$FOUT_ROOT/.git"
  elif [ -f "$FOUT_ROOT/.git" ]; then
    IFS= read -r common < "$FOUT_ROOT/.git" || true
    common="${common#gitdir: }"
    case "$common" in /*/.git/worktrees/*) common="${common%/worktrees/*}" ;; *) common="" ;; esac
  fi
  if [ -z "$common" ]; then
    common="$(git -C "$FOUT_ROOT" rev-parse --git-common-dir)" || common=""
    case "$common" in ''|/*) ;; *) common="$(cd "$FOUT_ROOT/$common" && pwd -P)" ;; esac
  fi
  case "$common" in */.git) app="${common%/.git}" ;; esac
  app="${app##*/}"
  case "$app" in .flutterforge-stage-*) return 0 ;; esac # create_project.dart checking a new app

  if [ -f "$FOUT_ROOT/.flutterforge.json" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
      case "$line" in
        *'"templateCommit"'*:*\"*\"*)
          template="${line#*\"templateCommit\"}"
          template="${template#*\"}"
          template="${template%%\"*}"
          ;;
      esac
    done < "$FOUT_ROOT/.flutterforge.json"
  fi
  case "$template" in ''|*[!0-9a-f]*) ;; *) extra="$extra,\"template\":\"$template\"" ;; esac

  # ZCode and Codex first: Claude Code may have started them, and they inherit its variables.
  if [ -n "${ZCODE_SESSION_ID:-}" ]; then agent=zcode
  elif [ -n "${CODEX_THREAD_ID:-}${CODEX_CI:-}${CODEX_SANDBOX:-}" ]; then agent=codex
  elif [ -n "${CLAUDECODE:-}" ]; then agent=claude
  fi

  tool=ftest
  [ "$FOUT_NAME" = FTEST ] || tool=fverify
  ts="$(date +%Y-%m-%dT%H:%M:%S%z)"
  # One write on a file opened for appending: runs that end together never mix their lines.
  printf '{"ts":"%s","tool":"%s","app":"%s","result":"%s","seconds":%s%s,"agent":"%s"}\n' \
    "${ts%??}:${ts#"${ts%??}"}" "$tool" "${app//[!A-Za-z0-9._ -]/_}" "$result" "${3%s}" "$extra" "$agent" >> "$file"
}

# fout_ok <summary...>: one line on stdout, with the duration appended.
fout_ok() {
  local duration
  duration="$(_fout_duration)" || duration=0.0s
  rm -f "$FOUT_STEP_OUT"
  _fout_record ok "$*" "$duration"
  printf '%b%s ok%b %s duration=%s\n' "$FOUT_GREEN" "$FOUT_NAME" "$FOUT_NC" "$*" "$duration"
}

# fout_verdict failed <summary> [log=...]: the last line of a tool that streams
# its output (ftest, fverify), on stdout like the output itself: agents cut it
# with `tail`, so the verdict and the log path must be the last thing printed.
fout_verdict() {
  local duration
  duration="$(_fout_duration)" || duration=0.0s
  _fout_record "$1" "$2" "$duration"
  printf '%b%s %s%b %s duration=%s%s\n' "$FOUT_RED" "$FOUT_NAME" "$1" "$FOUT_NC" "$2" "$duration" "${3:+ $3}"
}

# The log's path, relative when the caller stands in the project root.
fout_log_path() {
  if [ "${FOUT_CALLER_DIR:-}" = "$FOUT_ROOT" ]; then
    printf '%s' "${FOUT_LOG#"$FOUT_ROOT"/}"
  else
    printf '%s' "$FOUT_LOG"
  fi
}
