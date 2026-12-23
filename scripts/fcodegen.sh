#!/usr/bin/env bash
# =============================================================================
# fcodegen.sh — dependencies, localization and model code generation in one
# command, with bounded output.
#
# Usage:
#   ./scripts/fcodegen.sh                  # = --all: deps, l10n, models
#   ./scripts/fcodegen.sh --l10n           # flags combine: --deps --l10n --models
#   ./scripts/fcodegen.sh --models --verbose
#
# Steps always run in this order and stop at the first failure:
#   deps    flutter pub get
#   l10n    flutter gen-l10n                 (skipped without l10n.yaml)
#   models  dart run build_runner build --delete-conflicting-outputs
#                                            (skipped without build_runner in
#                                             pubspec.yaml; always a full build)
#
# Success: one line on stdout. Failure: a bounded block on stderr (see
# docs/maintaining.md "Script output"); the full output is in the log whose
# path the `Log:` line gives. --verbose streams the tools' output live.
#
# Two runs in the same app wait for each other (lock in
# .dart_tool/flutterforge/locks/fcodegen); runs in different apps do not.
#
# Exit codes: 0 ok, 1 failure, 2 usage / not inside an app.
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=fout.sh
. "$SCRIPT_DIR/fout.sh"

usage() {
  echo "Usage: ./scripts/fcodegen.sh [--all] [--deps] [--l10n] [--models] [--verbose]" >&2
  echo "  No step flag runs all steps (deps, l10n, models)." >&2
}

DO_DEPS=false
DO_L10N=false
DO_MODELS=false
for arg in "$@"; do
  case "$arg" in
    --all) DO_DEPS=true; DO_L10N=true; DO_MODELS=true ;;
    --deps) DO_DEPS=true ;;
    --l10n) DO_L10N=true ;;
    --models) DO_MODELS=true ;;
    --verbose) FOUT_VERBOSE=1 ;;
    -h|--help) usage 2>&1; exit 0 ;;
    *) echo "fcodegen: unknown argument '$arg'" >&2; usage; exit 2 ;;
  esac
done
if [ "$DO_DEPS" = false ] && [ "$DO_L10N" = false ] && [ "$DO_MODELS" = false ]; then
  DO_DEPS=true; DO_L10N=true; DO_MODELS=true
fi

APP_ROOT=""
dir="$PWD"
while [ "$dir" != "/" ]; do
  if [ -f "$dir/pubspec.yaml" ]; then APP_ROOT="$dir"; break; fi
  dir="$(dirname "$dir")"
done
if [ -z "$APP_ROOT" ]; then
  echo "Could not find pubspec.yaml." >&2
  exit 2
fi
cd "$APP_ROOT"

# --- Project-local lock (mkdir; stale when its owner pid is gone) ------------
LOCK_DIR="$APP_ROOT/.dart_tool/flutterforge/locks/fcodegen"
LOCK_HELD=false

lock_release() {
  if [ "$LOCK_HELD" = true ]; then
    rm -rf "$LOCK_DIR"
    LOCK_HELD=false
  fi
}

lock_owner() {
  if [ -f "$LOCK_DIR/owner" ]; then sed -n '1p' "$LOCK_DIR/owner" 2>/dev/null || true; fi
}

lock_acquire() {
  mkdir -p "$(dirname "$LOCK_DIR")"
  local announced=false owner
  while :; do
    if mkdir "$LOCK_DIR" 2>/dev/null; then
      printf '%s\n' "$$" > "$LOCK_DIR/owner"
      LOCK_HELD=true
      return 0
    fi
    owner="$(lock_owner)"
    if [ -n "$owner" ]; then
      if ! kill -0 "$owner" 2>/dev/null; then
        rm -rf "$LOCK_DIR" # holder is gone
        continue
      fi
    elif [ -n "$(find "$LOCK_DIR" -maxdepth 0 -mmin +1 2>/dev/null || true)" ]; then
      rm -rf "$LOCK_DIR" # abandoned between mkdir and the owner write
      continue
    fi
    if [ "$announced" = false ]; then
      echo "fcodegen: waiting for another run in this app (pid ${owner:-unknown})"
      announced=true
    fi
    sleep 1
  done
}

trap 'lock_release' EXIT
trap 'lock_release; exit 130' INT
trap 'lock_release; exit 143' TERM

lock_acquire

fout_init FCODEGEN "$APP_ROOT"

RAN=""
SKIPPED=""
add_ran() { RAN="${RAN:+$RAN,}$1"; }
add_skipped() { SKIPPED="${SKIPPED:+$SKIPPED,}$1"; }

if [ "$DO_DEPS" = true ]; then
  if fout_step deps flutter pub get; then
    add_ran deps
  else
    fout_fail deps "fix pubspec.yaml (see above), then ./scripts/fcodegen.sh" fout_extract_tail 20
  fi
fi

if [ "$DO_L10N" = true ]; then
  if [ -f "$APP_ROOT/l10n.yaml" ]; then
    if fout_step l10n flutter gen-l10n; then
      add_ran l10n
    else
      fout_fail l10n "fix the ARB message, then ./scripts/fcodegen.sh --l10n (./scripts/farb.sh check locates ICU errors)" fout_extract_tail 20
    fi
  else
    add_skipped l10n
  fi
fi

if [ "$DO_MODELS" = true ]; then
  if grep -qE '^[[:space:]]*build_runner:' "$APP_ROOT/pubspec.yaml"; then
    # Full build, never --build-filter: build_runner deletes every previous
    # output outside the filter (other features' .freezed/.g files).
    if fout_step models dart run build_runner build --delete-conflicting-outputs; then
      add_ran models
    else
      fout_fail models "fix the model, then ./scripts/fcodegen.sh --models" fout_extract_grep '\[SEVERE\]|[Ee]rror' 30
    fi
  else
    add_skipped models
  fi
fi

fout_ok "steps=${RAN:--}${SKIPPED:+ skipped=$SKIPPED}"
