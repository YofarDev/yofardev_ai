#!/usr/bin/env bash
# =============================================================================
# fverify.sh — one-command quality gate to run before finishing a change.
#
# Runs, in order:
#   1. dart format --output=none --set-exit-if-changed <source dirs>  (CHECK only —
#      without --fix this script never rewrites files)
#   1b. scripts/farb.sh check — the ARB translation gate (when the app has
#      ARB files and uv is installed)
#   2. flutter analyze
#   3. flutter test via scripts/ftest.sh (one aggregated entrypoint; the
#      architecture gate runs whenever lib/ changed since its last green run)
#
# --fix (opt-in, mutating): first runs `dart fix --apply` (refused when the
# preview spans more than FVERIFY_FIX_MAX_FILES files) and `dart format` on the
# source dirs,
# then the same gate — preparation and verification in one command. CI and
# the default invocation stay non-mutating.
#
# A formatting failure does not stop the run: analysis and tests still
# execute so every problem is reported in one pass. An analysis failure
# stops before tests (they would only repeat the same compile errors).
#
# Tests use `--reporter failures-only` (passing tests print nothing) unless a
# reporter is passed explicitly, e.g. `fverify.sh --reporter expanded`.
#
# Always ends with one verdict line, so `| tail` or a lost exit code never hides
# the result: `FVERIFY ok steps=format,arb,analyze,test duration=52.1s`, or the
# first problems of each failed step and then
#   FVERIFY failed steps=format,test duration=52.1s log=.dart_tool/flutterforge/logs/...
# The log holds the whole output: read it instead of running the gate again.
#
# Commit guard: a green full run is recorded (scripts/fguard.sh) and a git
# pre-commit hook, installed on the first run outside CI, refuses app code that
# has not passed. Runs narrowed by extra test arguments are not recorded.
#
# Already passed: when this exact content (every file, generated code, resolved
# packages, Flutter version) passed a full run in the last 12 hours, in this
# checkout or another worktree of it, the gate says so and ends green at once.
# FORGE_VERIFY_ALWAYS=1 runs it anyway; CI, --coverage and runs with other
# arguments always run. A state passed without --fix does not skip --fix.
#
# Codegen prerequisites: `flutter pub get`, `flutter gen-l10n` and
# `dart run build_runner build --delete-conflicting-outputs` must already have
# been run, or analysis will fail on missing generated parts.
#
# Exits non-zero if any step fails. Arguments other than --fix are forwarded
# to `flutter test` (e.g. `fverify.sh --coverage`).
#
# Machine-wide queue: the gate waits for a free slot shared by every
# FlutterForge app on this machine (scripts/fqueue.sh), so parallel agents in
# several projects take turns instead of freezing the machine, and analysis
# and tests run at lower CPU priority. FORGE_QUEUE=0 disables it (CI);
# FORGE_QUEUE_SLOTS (see scripts/fqueue.sh), FORGE_NICE and FORGE_TEST_CONCURRENCY tune it.
#
# Usage:
#   ./scripts/fverify.sh          # check only
#   ./scripts/fverify.sh --fix    # dart fix + dart format, then check
# =============================================================================

set -euo pipefail

# -- Help (before anything else runs) --
for arg in "$@"; do
  case "$arg" in
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/fverify.sh [--fix] [flutter test options]

The gate to run once a change is done: format check, translation check,
analysis, then every test.

  --fix   first run `dart fix --apply` and `dart format` (rewrites files)

Content that already passed in the last 12 hours is not run again
(FORGE_VERIFY_ALWAYS=1 forces it).
Ends with the first problems of each failed step, then `FVERIFY ok ...` or
`FVERIFY failed steps=... log=<path>`: read that log for the rest.
Exit 0 ok, 1 failure, 2 usage. While iterating use ./scripts/ftest.sh PATH.
USAGE
      exit 0 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=fqueue.sh
. "$SCRIPT_DIR/fqueue.sh"
# shellcheck source=fout.sh
. "$SCRIPT_DIR/fout.sh"
FOUT_CALLER_DIR="$PWD"

# -- Colours ------------------------------------------------------------------
GREEN='\033[0;32m'; RED='\033[0;31m'; CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'
# Colours only on an interactive terminal: agents, pipes and CI get plain text
# (ANSI escapes are pure noise in a captured log). NO_COLOR is honoured too.
if [ ! -t 1 ] || [ -n "${NO_COLOR:-}" ]; then
  GREEN=''; RED=''; CYAN=''; BOLD=''; RESET=''
fi

# Everything printed also goes to the run's log (/dev/null until it exists).
VERIFY_LOG=/dev/null
say()   { echo -e "$*" | tee -a "$VERIFY_LOG"; }
step()  { say "\n${CYAN}[verify]${RESET} $*"; }
ok()    { say "${GREEN}[ ok  ]${RESET} $*"; }
fail()  { say "${RED}[fail ]${RESET} $*"; }

# Runs a command with its output in the log, then prints it; returns its status.
# Not a pipe: this shell must stay free to stop the command when interrupted.
# step_output prints the output again, to pick the problems from.
STEP_FROM=1
logged() {
  local status=0
  STEP_FROM=$(($(wc -l < "$VERIFY_LOG") + 1))
  "$@" >> "$VERIFY_LOG" 2>&1 || status=$?
  step_output
  return "$status"
}
step_output() { tail -n "+$STEP_FROM" "$VERIFY_LOG"; }

# The first 3 lines of stdin (cut at 240 characters), each after "$1"; the last
# one says how many more there are.
first_problems() {
  # C locale: macOS awk aborts on a multi-byte character cut in two.
  env LC_ALL=C awk -v label="$1" '
    ++n <= 3 {
      gsub(/^[ \t]+|[ \t]+$/, "")
      if (length($0) > 240) {
        $0 = substr($0, 1, 240)
        sub(/[\300-\377][\200-\277]*$/, "")
        $0 = $0 "…"
      }
      line[n] = "✗ " label ": " $0
    }
    END { for (i = 1; i <= n && i <= 3; i++) print line[i] (i == 3 && n > 3 ? " (and " n - 3 " more)" : "") }
  '
}

# Problems of the steps that failed, in order, for the end of the run.
FAILED_STEPS=""
PROBLEMS=""
step_failed() { # <step> <problem lines>
  FAILED_STEPS="${FAILED_STEPS:+$FAILED_STEPS,}$1"
  if [ -n "$2" ]; then
    PROBLEMS="${PROBLEMS:+$PROBLEMS
}$2"
  fi
}
# Ends a red run: problems, then the verdict on the last line.
finish_red() {
  if [ -n "$PROBLEMS" ]; then
    printf '%s\n' "$PROBLEMS"
  fi
  fout_verdict failed "steps=$FAILED_STEPS" "log=$(fout_log_path)" | tee -a "$VERIFY_LOG"
  exit 1
}

# -- Arguments ----------------------------------------------------------------
# Bash 3.2 + `set -u`: rebuild the positional parameters instead of using an
# array (an empty array expansion is an unbound-variable error there).
FIX=false
HAS_REPORTER=false
FULL_RUN=true # false once an argument could narrow the test run
MAY_SKIP=true  # false when the run must produce something, or test less
SKIP_VALUE=false
remaining=$#
while [ "$remaining" -gt 0 ]; do
  arg="$1"; shift
  if [ "$SKIP_VALUE" = true ]; then
    SKIP_VALUE=false
  else
    case "$arg" in
      -r|--reporter) SKIP_VALUE=true ;;
      --fix|--reporter=*|--coverage) ;;
      *) FULL_RUN=false ;;
    esac
  fi
  if [ "$arg" = --coverage ]; then MAY_SKIP=false; fi
  case "$arg" in
    --changed|--changed=*)
      echo "fverify always runs the full gate; use ./scripts/ftest.sh --changed while iterating." >&2
      exit 2
      ;;
    --fix) FIX=true ;;
    -r|--reporter|--reporter=*) HAS_REPORTER=true; set -- "$@" "$arg" ;;
    *) set -- "$@" "$arg" ;;
  esac
  remaining=$((remaining - 1))
done
[ "$HAS_REPORTER" = true ] || set -- --reporter failures-only "$@"

# -- Find project root --------------------------------------------------------
PROJECT_ROOT=""
dir="$PWD"
while [[ "$dir" != "/" ]]; do
  [[ -f "$dir/pubspec.yaml" ]] && PROJECT_ROOT="$dir" && break
  dir="$(dirname "$dir")"
done
[[ -z "$PROJECT_ROOT" ]] && fail "Could not find pubspec.yaml." && exit 1
cd "$PROJECT_ROOT"

FOUT_SCOPE=full
[ "$FULL_RUN" = true ] || FOUT_SCOPE=options
# -- Already passed? ----------------------------------------------------------
if [ "$FULL_RUN" = false ] || [ "${CI:-}" = "true" ] || [ "${FORGE_VERIFY_ALWAYS:-0}" = "1" ] \
  || [ ! -f "$SCRIPT_DIR/fguard.sh" ]; then
  MAY_SKIP=false
fi
MODE=check
[ "$FIX" = false ] || MODE=fix
PASSED_STATE=""
# Ends the run green when the content now in the folder has already passed.
skip_if_passed() {
  [ "$MAY_SKIP" = true ] || return 0
  local minutes
  PASSED_STATE="$(bash "$SCRIPT_DIR/fguard.sh" state || true)"
  [ -n "$PASSED_STATE" ] || return 0
  minutes="$(bash "$SCRIPT_DIR/fguard.sh" was-passed "$MODE" "$PASSED_STATE")" || return 0
  bash "$SCRIPT_DIR/fguard.sh" install || true
  bash "$SCRIPT_DIR/fguard.sh" record "$(bash "$SCRIPT_DIR/fguard.sh" fingerprint || true)" || true
  [ -n "$FOUT_LOG" ] || fout_init FVERIFY "$PROJECT_ROOT"
  VERIFY_LOG="$FOUT_LOG"
  ok "this exact content passed the gate $minutes min ago: not run again (FORGE_VERIFY_ALWAYS=1 runs it)."
  fout_ok "already-passed=${minutes}min" | tee -a "$VERIFY_LOG"
  exit 0
}
skip_if_passed # before waiting in the queue

fqueue_acquire "fverify"
START_TS=$SECONDS
fout_init FVERIFY "$PROJECT_ROOT"
VERIFY_LOG="$FOUT_LOG"
# As fqueue.sh sets them, plus the verdict.
trap 'fqueue_release; fout_verdict failed interrupted "log=$(fout_log_path)"; exit 130' INT
trap 'fqueue_release; fout_verdict failed interrupted "log=$(fout_log_path)"; exit 143' TERM

# Another worktree may have passed the same content during the wait.
if [ "$SECONDS" -gt 5 ]; then skip_if_passed; fi

# Formatting covers the Dart source roots only. A bare `dart format .` also
# walks gitignored trees such as build/ (Swift Package Manager checkouts,
# vendored plugin code) and fails or rewrites code the app does not own.
FORMAT_DIRS=""
for candidate in lib test bin tool integration_test test_driver; do
  [ -d "$candidate" ] && FORMAT_DIRS="$FORMAT_DIRS $candidate"
done
FORMAT_DIRS="${FORMAT_DIRS# }"
[ -n "$FORMAT_DIRS" ] || FORMAT_DIRS="lib"

# -- 0. Optional preparation (--fix only; the only mutating path) ----------------
# `dart fix` is previewed first: lint autofixes touch a few files, but after an
# SDK upgrade it can also carry a sweeping migration (e.g. hundreds of files
# moved to a new package plus new pubspec dependencies). Above
# FVERIFY_FIX_MAX_FILES files (default 25) nothing is applied; run
# `dart fix --apply` yourself once you have decided on that migration.
if [ "$FIX" = true ]; then
  MAX_FIX_FILES="${FVERIFY_FIX_MAX_FILES:-25}"
  step "dart fix (preview)"
  if ! FIX_PREVIEW="$(fqueue_nice dart fix --dry-run 2>&1)"; then
    printf '%s\n' "$FIX_PREVIEW" | tee -a "$VERIFY_LOG"
    fail "dart fix --dry-run failed."
    step_failed fix ""
    finish_red
  fi
  FIX_FILES="$(printf '%s\n' "$FIX_PREVIEW" | sed -nE 's/.*proposed fix(es)? in ([0-9]+) files?.*/\2/p' | head -n 1)"
  if [ -z "$FIX_FILES" ] || [ "$FIX_FILES" -eq 0 ]; then
    ok "nothing to fix"
  elif [ "$FIX_FILES" -gt "$MAX_FIX_FILES" ]; then
    printf '%s\n' "$FIX_PREVIEW" >> "$VERIFY_LOG"
    printf '%s\n' "$FIX_PREVIEW" | sed -n '1,20p'
    fail "dart fix proposes changes in $FIX_FILES files (limit $MAX_FIX_FILES) — likely an SDK migration."
    fail "Not applied. Review it, then run 'dart fix --apply' deliberately (or raise FVERIFY_FIX_MAX_FILES)."
    step_failed fix ""
    finish_red
  else
    step "dart fix --apply ($FIX_FILES file(s))"
    if ! logged fqueue_nice dart fix --apply; then
      fail "dart fix --apply failed."
      step_failed fix ""
      finish_red
    fi
  fi
  step "dart format $FORMAT_DIRS"
  # shellcheck disable=SC2086 # word-split on purpose: plain directory names
  if ! logged dart format $FORMAT_DIRS; then
    fail "dart format failed (syntax error?) — see above."
    step_failed format "$(step_output | grep -E '^(Could not format|line [0-9]+, column)' | first_problems format)"
    finish_red
  fi
fi

# -- Commit guard: fingerprint the code now, so an edit made while the gate runs
# is not recorded as verified.
GUARD_FINGERPRINT=""
if [ "${CI:-}" != "true" ] && [ -f "$SCRIPT_DIR/fguard.sh" ]; then
  bash "$SCRIPT_DIR/fguard.sh" install || true
  [ "$FULL_RUN" = false ] || GUARD_FINGERPRINT="$(bash "$SCRIPT_DIR/fguard.sh" fingerprint || true)"
fi

# The content to record if it passes: as it is now, after --fix rewrote it.
if [ "$FULL_RUN" = true ] && [ "${CI:-}" != "true" ] && [ -f "$SCRIPT_DIR/fguard.sh" ] \
  && { [ "$FIX" = true ] || [ -z "$PASSED_STATE" ]; }; then
  PASSED_STATE="$(bash "$SCRIPT_DIR/fguard.sh" state || true)"
fi

# -- 1. Format check (non-mutating) ---------------------------------------------
FORMAT_OK=true
step "dart format check"
# shellcheck disable=SC2086
if logged dart format --output=none --set-exit-if-changed $FORMAT_DIRS; then
  ok "formatting compliant"
else
  FORMAT_OK=false
  fail "dart format would change the files listed above."
  fail "Run 'dart format $FORMAT_DIRS' (or './scripts/fverify.sh --fix'). Continuing with analysis and tests."
  step_failed format "$(step_output | grep -E '^(Changed|Could not format|line [0-9]+, column) ' | tr '\n' ' ' \
    | first_problems 'format (./scripts/fverify.sh --fix repairs it)')"
fi

# -- 1b. ARB translation gate (non-mutating) -------------------------------------
# scripts/farb.sh check: keys, placeholders, ICU syntax, CLDR plural categories,
# glossary terms, script and length rules for every translated ARB file. Runs
# only when the app has a template ARB; needs uv. Locally a missing uv skips it
# with a notice; on CI (CI=true) a missing uv fails the gate, so unchecked
# translations never pass there. A failure does not stop the run, like the
# format check, so analysis and tests still report in the same pass.
ARB_OK=true
ARB_RAN=false
ARB_SKIPPED=false
if [ -f "$SCRIPT_DIR/farb.sh" ] && { [ -f l10n.yaml ] || [ -f lib/l10n/app_en.arb ]; }; then
  step "ARB gate (scripts/farb.sh check)"
  if ! command -v uv >/dev/null 2>&1 && [ "${CI:-}" = "true" ]; then
    ARB_OK=false
    fail "uv not found — the ARB gate cannot run on CI. Install uv in the workflow (astral-sh/setup-uv)."
    step_failed arb "✗ arb: uv not found"
  elif ! command -v uv >/dev/null 2>&1; then
    ARB_SKIPPED=true
    say "[verify] uv not found — ARB gate skipped (install uv to enforce it)."
  elif logged bash "$SCRIPT_DIR/farb.sh" check; then
    ARB_RAN=true
    ok "ARB files pass"
  else
    ARB_OK=false
    fail "ARB gate failed — fix the translations listed above. Continuing with analysis and tests."
    step_failed arb "$(step_output | grep -E '^[^ ]+:[^:]*: [a-z-]+: ' | grep -v '^warn: ' | first_problems arb)"
  fi
fi

# The analyzer only says "Target of URI doesn't exist" for a missing generated
# part; name the cause.
explain_missing_parts() {
  local file part missing=false
  while IFS= read -r file; do
    for part in $(sed -nE "s/^part ['\"]([^'\"]+\.(freezed|g)\.dart)['\"];.*/\1/p" "$file"); do
      [ -f "$(dirname "$file")/$part" ] && continue
      fail "missing generated part: $file -> $part"
      missing=true
    done
  done < <(grep -rlE "^part .*\.(freezed|g)\.dart" lib --include='*.dart' 2>/dev/null)
  [ "$missing" = true ] || return 0
  fail "Run ./scripts/fcodegen.sh (= dart run build_runner build --delete-conflicting-outputs). Still missing? build.yaml generates only for its"
  fail "generate_for folders (default: @freezed in models/ or bloc/, JSON in models/): move the class there."
}

# -- 2. Static analysis ---------------------------------------------------------
step "flutter analyze"
if logged fqueue_nice flutter analyze --no-pub; then
  ok "analyze clean"
else
  ANALYZE_LINES="$(step_output | grep -E '^ *(error|warning|info) (•|-) ' || true)"
  step_failed analyze "$( { printf '%s\n' "$ANALYZE_LINES" | grep -E '^ *error '
    printf '%s\n' "$ANALYZE_LINES" | grep -E '^ *(warning|info) '; } | first_problems analyze)"
  fail "flutter analyze reported issues — fix them before finishing."
  explain_missing_parts
  finish_red
fi

# -- 3. Tests -------------------------------------------------------------------
# Tests run through ftest.sh (same queue slot — this script already holds it):
# a full run compiles test files into a few parallel shards, skips an unchanged
# architecture gate, and prints each compile error once.
step "flutter test $* (via scripts/ftest.sh)"
if FORGE_FTEST_NESTED=1 bash "$SCRIPT_DIR/ftest.sh" "$@" 2>&1 | tee -a "$VERIFY_LOG"; then
  ok "all tests passed"
else
  # ftest.sh has just printed the failing tests and why.
  PROBLEMS=""
  step_failed test ""
  finish_red
fi

ELAPSED=$((SECONDS - START_TS))
if [ "$ARB_OK" = false ]; then
  echo ""
  fail "analyze ✓   test ✓   but the ARB gate FAILED (${ELAPSED}s) — see the ARB step above."
  finish_red
fi
if [ "$FORMAT_OK" = false ]; then
  echo ""
  fail "analyze ✓   test ✓   but formatting is NOT compliant (${ELAPSED}s) — see the format step above."
  finish_red
fi
if [ -n "$GUARD_FINGERPRINT" ]; then
  bash "$SCRIPT_DIR/fguard.sh" record "$GUARD_FINGERPRINT" || true
fi
# Only what was the same from start to end, with every step run, is skipped later.
if [ -n "$PASSED_STATE" ] && [ "$ARB_SKIPPED" = false ] \
  && [ "$(bash "$SCRIPT_DIR/fguard.sh" state || true)" = "$PASSED_STATE" ]; then
  bash "$SCRIPT_DIR/fguard.sh" passed "$MODE" "$PASSED_STATE" || true
fi
echo ""
echo -e "${BOLD}-- verify -----------------------------------------------------------${RESET}"
echo -e "  ${GREEN}format ✓   analyze ✓   test ✓   (${ELAPSED}s)${RESET}"
echo -e "  ${GREEN}Ready to finish.${RESET}"
fout_ok "steps=format$([ "$ARB_RAN" = false ] || printf ',arb'),analyze,test" | tee -a "$VERIFY_LOG"
