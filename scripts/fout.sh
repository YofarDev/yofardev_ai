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
# Colours only on a terminal, never with NO_COLOR. Bash 3.2 compatible.
# =============================================================================

FOUT_NAME=""
FOUT_ROOT=""
FOUT_LOG=""
FOUT_STEP_OUT=""
FOUT_VERBOSE="${FOUT_VERBOSE:-0}"
FOUT_START=""
FOUT_KEEP_LOGS=10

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

# fout_ok <summary...>: one line on stdout, with the duration appended.
fout_ok() {
  rm -f "$FOUT_STEP_OUT"
  printf '%b%s ok%b %s duration=%s\n' "$FOUT_GREEN" "$FOUT_NAME" "$FOUT_NC" "$*" "$(_fout_duration)"
}

# fout_verdict failed <summary> [log=...]: the last line of a tool that streams
# its output (ftest, fverify), on stdout like the output itself: agents cut it
# with `tail`, so the verdict and the log path must be the last thing printed.
fout_verdict() {
  printf '%b%s %s%b %s duration=%s%s\n' "$FOUT_RED" "$FOUT_NAME" "$1" "$FOUT_NC" "$2" \
    "$(_fout_duration)" "${3:+ $3}"
}

# The log's path, relative when the caller stands in the project root.
fout_log_path() {
  if [ "${FOUT_CALLER_DIR:-}" = "$FOUT_ROOT" ]; then
    printf '%s' "${FOUT_LOG#"$FOUT_ROOT"/}"
  else
    printf '%s' "$FOUT_LOG"
  fi
}
