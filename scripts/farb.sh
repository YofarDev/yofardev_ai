#!/usr/bin/env bash
# Blocking quality gate for Flutter ARB translation files (see farb.py).
# Requires uv. Runs under macOS stock Bash 3.2.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'USAGE'
Usage:
  farb.sh check [arb-dir] [--lang xx] [--glossary PATH]
  farb.sh diff [arb-dir] [--base REF] [--lang xx] [--json]
  farb.sh score <lang>
  farb.sh -h | --help

check   Validate every translation ARB against the template (JSON, keys,
        ICU syntax/placeholders/plural categories, glossary, length, script,
        untranslated, whitespace, ending). Exit 0 clean, 1 failures, 2 usage.
diff    Advisory: which translations to look at again after the source ARB
        file changed (potentially outdated, missing, still present after a
        deletion), against the merge-base of REF and HEAD. Exit 0 whatever
        the findings, 2 for usage, config, not a git repository or a base
        that does not resolve. Uncommitted changes count.
score   Advisory quality scoring (not implemented yet).

Options for check:
  arb-dir          ARB directory (default: arb-dir of l10n.yaml, else lib/l10n)
  --lang xx        check one locale only (pt-BR or pt_BR)
  --glossary PATH  glossary file (default: l10n/glossary.yaml)

Options for diff:
  arb-dir          ARB directory (default: as for check)
  --base REF       compare with `git merge-base REF HEAD` (default: main, else
                   master, else HEAD = uncommitted changes only)
  --lang xx        one locale only (pt-BR or pt_BR)
  --json           machine-readable output, with each key's @metadata
USAGE
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  check|score|diff) ;;
  *) usage >&2; exit 2 ;;
esac

command -v uv >/dev/null 2>&1 || { echo 'farb: error: uv is required.' >&2; exit 2; }

# Does the command line carry an explicit arb-dir positional?
HAS_DIR=0
SKIP=0
for a in "${@:2}"; do
  if [ "$SKIP" = 1 ]; then SKIP=0; continue; fi
  case "$a" in
    --lang|--glossary|--base) SKIP=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) ;;
    *) HAS_DIR=1 ;;
  esac
done

ROOT=""
dir="$PWD"
while :; do
  if [ -f "$dir/pubspec.yaml" ]; then ROOT="$dir"; break; fi
  [ "$dir" = "/" ] && break
  dir="$(dirname "$dir")"
done
if [ -z "$ROOT" ]; then
  if [ "$HAS_DIR" = 1 ] || [ "$1" = score ] || [ "$1" = diff ]; then
    ROOT="$PWD"
  else
    echo 'farb: error: no pubspec.yaml found above the current directory.' >&2
    exit 2
  fi
fi

exec uv run --no-project --with 'babel>=2.16' --with 'pyyaml>=6' python "$SCRIPT_DIR/farb.py" --root "$ROOT" "$@"
