#!/usr/bin/env bash
# Preview Dart import repairs; --apply edits URI tokens and verifies.
# Requires uv and Flutter. The helper uses only Python's standard library.
set -euo pipefail

# -- Help (before anything else runs) --
for arg in "$@"; do
  case "$arg" in
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/fimp.sh           preview the import repairs, write nothing
       ./scripts/fimp.sh --apply   write them, then analyze

Repairs imports broken by moved or renamed files, in lib/ and test/. Review the
preview first: --apply keeps its edits even if the analysis then fails.
Needs uv and Flutter.
USAGE
      exit 0 ;;
  esac
done
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v uv >/dev/null 2>&1 || { echo 'Error: uv is required.' >&2; exit 1; }
exec uv run --no-project "$SCRIPT_DIR/fimp.py" "$@"
