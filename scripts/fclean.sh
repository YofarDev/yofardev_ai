#!/usr/bin/env bash
# Reclaim disk space in a FlutterForge app (see fclean.py for the rules).
# Dry run by default; --apply deletes. Requires uv. Runs under macOS stock Bash 3.2.
#
#   ./scripts/fclean.sh                          # dry run for this app
#   ./scripts/fclean.sh --apply                  # remove everything listed
#   ./scripts/fclean.sh --except build --apply   # keep build caches (app in use)
#   ./scripts/fclean.sh --only worktrees,renders
#   ./scripts/fclean.sh ../other_app ../third_app
#
# Categories: build, renders, deps, worktrees. Only git-ignored paths holding no
# tracked file are removed; worktrees only when clean and idle (branches kept).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

command -v uv >/dev/null 2>&1 || { echo 'fclean: error: uv is required.' >&2; exit 2; }

exec uv run --no-project --quiet python "$SCRIPT_DIR/fclean.py" "$@"
