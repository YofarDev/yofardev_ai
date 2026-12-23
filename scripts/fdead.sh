#!/usr/bin/env bash
# =============================================================================
# fdead.sh
#
# ADVISORY ONLY — this script never deletes anything.
#
# Reports lib/ files that no import/export/part chain reaches, using the
# resolved file graph of `fdeps.py imports` (not file names):
#
#   Dead       reachable from neither the production roots (lib/main*.dart,
#              bin/, tool/) nor the test roots (test/**/*_test.dart,
#              test/flutter_test_config.dart, integration_test/). Files that
#              only import each other are grouped as one cluster.
#   Test-only  reachable from tests but not from production, with the shortest
#              test path as evidence (test/a_test.dart → lib/x.dart → ...).
#
# A finding is a HINT for manual review, never proof that a file is safe to
# delete:
#
#   - Conditional imports: every branch counts as reachable, so a branch no
#     platform uses is never reported.
#   - Custom entry points (scripts/, other roots, code run by name through
#     reflection or build_runner) are not production roots.
#
# Exclusions (never reported):
#   - lib/main*.dart, test entry points, test/flutter_test_config.dart
#   - *.g.dart / *.freezed.dart / *.gen.dart (generated files)
#   - Feature barrels (lib/features/<name>/<name>.dart), index.dart and
#     *_exports.dart
#
# Usage:
#   ./fdead.sh            # scan lib/ only
#   ./fdead.sh --test     # scan lib/ and the helper files of test/
#
# The former --clean-dead / --clean-empty flags are rejected: deletion is
# disabled because findings require manual review.
# =============================================================================

set -euo pipefail

# -- Help (before anything else runs) --
for arg in "$@"; do
  case "$arg" in
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/fdead.sh [--test]

Read-only. Lists the lib/ files that nothing imports, and those reachable only
from tests. Advisory: it cannot prove that a file is safe to delete. Needs uv.

  --test   also scan the helper files of test/
USAGE
      exit 0 ;;
  esac
done

# -- Flags --------------------------------------------------------------------
INCLUDE_TEST=false

for arg in "$@"; do
  case $arg in
    --test) INCLUDE_TEST=true ;;
    --clean-dead|--clean-empty)
      echo "Error: deletion is disabled ('$arg' is no longer supported)."
      echo ""
      echo "This script is advisory only: its findings are textual basename"
      echo "matches and cannot prove that deleting a file is safe. Conditional"
      echo "directives, custom entry points, and filename collisions can all"
      echo "affect the results, so findings require manual review — nothing"
      echo "is ever deleted by this script."
      exit 1
      ;;
    *) echo "Unknown argument: $arg  (supported: --test)"; exit 1 ;;
  esac
done

# -- Colours ------------------------------------------------------------------
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; DIM='\033[2m'; RESET='\033[0m'
# Colours only on an interactive terminal: agents, pipes and CI get plain text
# (ANSI escapes are pure noise in a captured log). NO_COLOR is honoured too.
if [ ! -t 1 ] || [ -n "${NO_COLOR:-}" ]; then
  RED=''; GREEN=''; YELLOW=''; CYAN=''; BOLD=''; DIM=''; RESET=''
fi

log()  { echo -e "${CYAN}[info]${RESET}  $*"; }
ok()   { echo -e "${GREEN}[ ok ]${RESET}  $*"; }
warn() { echo -e "${YELLOW}[warn]${RESET}  $*"; }
dead() { echo -e "  ${RED}✗${RESET}  $*"; }

# -- Find project root --------------------------------------------------------
PROJECT_ROOT=""
dir="$PWD"
while [[ "$dir" != "/" ]]; do
  [[ -f "$dir/pubspec.yaml" ]] && PROJECT_ROOT="$dir" && break
  dir="$(dirname "$dir")"
done
[[ -z "$PROJECT_ROOT" ]] && echo "Could not find pubspec.yaml." && exit 1

cd "$PROJECT_ROOT"
LIB_DIR="$PROJECT_ROOT/lib"
TEST_DIR="$PROJECT_ROOT/test"

[[ ! -d "$LIB_DIR" ]] && echo "No lib/ directory found." && exit 1

log "Project root: $PROJECT_ROOT"
[[ "$INCLUDE_TEST" == true ]] && log "Scanning lib/ and test/" \
                               || log "Scanning lib/ only  (use --test to include test/)"

# -- Reachability (file graph from fdeps.py) -----------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if ! command -v uv >/dev/null 2>&1; then
  echo "fdead needs uv (it runs fdeps.py)." >&2
  exit 1
fi

FDEPS_ARGS=(dead)
[[ "$INCLUDE_TEST" == true ]] && FDEPS_ARGS+=(--test)
FDEPS_OUT="$(uv run --no-project "$SCRIPT_DIR/fdeps.py" "${FDEPS_ARGS[@]}")" || {
  echo "fdead: fdeps.py failed." >&2
  exit 1
}
DEAD_LINES=()
while IFS= read -r line; do
  DEAD_LINES+=("$line")
done <<<"$FDEPS_OUT"

CLUSTER_COUNT=0; DEAD_COUNT=0; TESTONLY_COUNT=0; CHECKED=0; SKIPPED=0
for line in ${DEAD_LINES[@]+"${DEAD_LINES[@]}"}; do
  case "$line" in
    CLUSTER\ *) CLUSTER_COUNT=$(( CLUSTER_COUNT + 1 )) ;;
    DEAD\ *) DEAD_COUNT=$(( DEAD_COUNT + 1 )) ;;
    TESTONLY\ *) TESTONLY_COUNT=$(( TESTONLY_COUNT + 1 )) ;;
    STATS\ *) read -r _ CHECKED SKIPPED <<<"$line" ;;
  esac
done

# -- Report (advisory only — nothing is ever deleted) --------------------------
echo ""
echo -e "${BOLD}-- Potentially Unreferenced Files (dead: no production or test path) --${RESET}"
if [[ $CLUSTER_COUNT -eq 0 && $DEAD_COUNT -eq 0 ]]; then
  ok "No dead files found. All $CHECKED checked files are reachable."
else
  for line in ${DEAD_LINES[@]+"${DEAD_LINES[@]}"}; do
    case "$line" in
      DEAD\ *) dead "${line#DEAD }" ;;
      CLUSTER\ *) dead "cluster (import each other): ${line#CLUSTER }" ;;
    esac
  done
fi

echo ""
echo -e "${BOLD}-- Test-only files (reached by tests, not by production) --------------${RESET}"
if [[ $TESTONLY_COUNT -eq 0 ]]; then
  ok "No test-only files found."
else
  for line in ${DEAD_LINES[@]+"${DEAD_LINES[@]}"}; do
    case "$line" in
      TESTONLY\ *) echo -e "  ${YELLOW}~${RESET}  ${line#TESTONLY }" ;;
    esac
  done
fi

if [[ $CLUSTER_COUNT -gt 0 || $DEAD_COUNT -gt 0 || $TESTONLY_COUNT -gt 0 ]]; then
  echo ""
  warn "Advisory: conditional-import branches all count as reachable, and custom entry"
  warn "points (scripts/, reflection, build_runner) are not roots. Nothing was deleted;"
  warn "review each file manually before removing anything yourself."
fi

# -- Step 6: find empty directories in lib/ (report only) ----------------------
EMPTY_DIRS=()
while IFS= read -r -d '' d; do
  # Exclude .gitkeep from making a directory "not empty"
  if [[ -z "$(find "$d" -mindepth 1 -type f ! -name ".gitkeep" -print -quit)" ]]; then
    EMPTY_DIRS+=("${d#$PROJECT_ROOT/}")
  fi
done < <(find "$LIB_DIR" -mindepth 1 -type d -print0 | sort -rz)

EMPTY_COUNT=${#EMPTY_DIRS[@]}

# -- Step 7: report empty directories (advisory only — nothing is removed) -----
echo ""
echo -e "${BOLD}-- Empty Directories in lib/ ----------------------------------------${RESET}"

if [[ $EMPTY_COUNT -eq 0 ]]; then
  ok "No empty directories found in lib/."
else
  echo -e "  ${YELLOW}${BOLD}$EMPTY_COUNT empty director$([ $EMPTY_COUNT -eq 1 ] && echo y || echo ies) found:${RESET}"
  echo ""
  for d in "${EMPTY_DIRS[@]}"; do
    echo -e "  ${YELLOW}⊘${RESET}  ${DIM}$d/${RESET}"
  done

  echo ""
  echo -e "${DIM}  Advisory only: nothing was removed. Remove empty directories (and"
  echo -e "  their .gitkeep files) manually if they are truly unused.${RESET}"
fi

echo ""
echo -e "${DIM}  Checked $CHECKED files  •  Skipped $SKIPPED (entry points/generated/barrels)  •  $EMPTY_COUNT empty dir(s)${RESET}"
echo ""
