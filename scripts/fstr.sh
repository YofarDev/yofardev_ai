#!/usr/bin/env bash

# Add localized strings to Flutter .arb files and regenerate localization files
# Usage: fstr.sh [--update] <keyName> <frString> <enString> [<keyName> <fr> <en>]... [projectPath]
#        fstr.sh [--update] --from <file.json> [projectPath]
#
# Any number of key/FR/EN triples is validated together, written in one pass,
# and followed by a single `flutter gen-l10n`. The ARB folder and file names
# come from l10n.yaml. Requires: uv, flutter.
#
# --from writes every language of the app, from a JSON file (or stdin with -):
#   {"dashboardWelcome": {"en": "Hello", "fr": "Bonjour", "de": "Hallo"}}
# Languages are named as in the ARB file names (pt_BR or pt-BR). Each text must
# pass the ARB gate (farb.sh check) before anything is written. It also adds the
# languages a key still lacks; run twice, it changes nothing the second time.
#
# After a run, the languages that still lack one of the keys are listed: the
# gate requires all of them.
#
# --update changes the text of keys that already exist, keeping their position
# and @key metadata. It is a flag, not a word: a key may be named "update".
#
# Validation comes before any write, and a failing gen-l10n restores the files;
# see scripts/internal/strings.py.
#
# --rename <old> <new> [--apply] [projectPath] renames a key in EVERY ARB file
# and in the Dart code (references resolved by the analyzer through
# scripts/fdart.dart). Without --apply it prints the exact edit list and writes
# nothing; see scripts/internal/rename.py.

set -e

# Colors for output
RED='\033[0;31m'
NC='\033[0m' # No Color
# Colours only on an interactive terminal: agents, pipes and CI get plain text
# (ANSI escapes are pure noise in a captured log). NO_COLOR is honoured too.
if [ ! -t 1 ] || [ -n "${NO_COLOR:-}" ]; then
  RED=''; NC=''
fi

# Check arguments: triples, optionally followed by the project path.
usage() {
    echo "Usage: fstr.sh [--update] <keyName> <frString> <enString> [<keyName> <fr> <en>]... [projectPath]"
    echo "       fstr.sh [--update] --from <file.json> [projectPath]"
    echo ""
    echo "  keyName     - lowerCamelCase localization key (e.g. dashboardWelcome)"
    echo "  frString    - French translation (source of truth)"
    echo "  enString    - English translation"
    echo "  projectPath - Flutter project (defaults to the current directory)"
    echo "  --from file - every language, from {\"key\": {\"en\": \"...\", \"fr\": \"...\", \"de\": \"...\"}} (- = stdin)"
    echo "  --update    - change existing keys instead of adding new ones"
    echo "  --rename old new [--apply] [projectPath]"
    echo "              - rename a key everywhere (preview by default; --apply writes)"
    echo "  -h, --help  - print this text and do nothing"
    echo ""
    echo "Example:"
    echo "  fstr.sh myNewKey \"Bonjour\" \"Hello\""
    echo "  fstr.sh titleKey \"Titre\" \"Title\" bodyKey \"Corps\" \"Body\""
}
# Fewer than three arguments cannot be a key and its texts, so --help is not one.
if [ $# -lt 3 ]; then
    for arg in "$@"; do
        case "$arg" in
            -h|--help) usage; exit 0 ;;
        esac
    done
fi
if [ "${1:-}" = "--rename" ]; then
    shift
    RENAME_APPLY=""
    RENAME_ARGS=()
    for arg in "$@"; do
        if [ "$arg" = "--apply" ]; then
            RENAME_APPLY="--apply"
        else
            RENAME_ARGS+=("$arg")
        fi
    done
    if [ ${#RENAME_ARGS[@]} -lt 2 ] || [ ${#RENAME_ARGS[@]} -gt 3 ]; then
        usage
        exit 1
    fi
    RENAME_ROOT="${RENAME_ARGS[2]:-.}"
    RENAME_ROOT=$(cd "$RENAME_ROOT" 2>/dev/null && pwd) || {
        echo -e "${RED}Error: Project path '${RENAME_ARGS[2]:-.}' does not exist${NC}"
        exit 1
    }
    RENAME_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    exec uv run --no-project --with 'pyyaml>=6' python "$RENAME_DIR/internal/rename.py" \
        "$RENAME_ROOT" "${RENAME_ARGS[0]}" "${RENAME_ARGS[1]}" $RENAME_APPLY
fi
MODE=add
FROM=""
while :; do
    case "${1:-}" in
        --update) MODE=update; shift ;;
        --from=*) FROM="${1#--from=}"; shift ;;
        --from) FROM="${2:-}"; shift; [ $# -eq 0 ] || shift ;;
        *) break ;;
    esac
    if [ -z "$FROM" ] && [ "$MODE" = add ]; then
        usage
        exit 1
    fi
done
PROJECT_PATH="."
TRIPLES=()
if [ -n "$FROM" ]; then
    if [ $# -gt 1 ]; then
        usage
        exit 1
    fi
    PROJECT_PATH="${1:-.}"
else
    if [ $# -lt 3 ] || [ $(( $# % 3 )) -eq 2 ]; then
        usage
        exit 1
    fi
    if [ $(( $# % 3 )) -eq 1 ]; then
        PROJECT_PATH="${!#}"
    fi
    while [ $# -ge 3 ]; do
        TRIPLES+=("$1" "$2" "$3")
        shift 3
    done
fi

# Resolve to absolute path
PROJECT_ROOT=$(cd "$PROJECT_PATH" 2>/dev/null && pwd) || {
    echo -e "${RED}Error: Project path '$PROJECT_PATH' does not exist${NC}"
    exit 1
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
run_strings() {
    exec uv run --no-project --with 'babel>=2.16' --with 'pyyaml>=6' \
        python "$SCRIPT_DIR/internal/strings.py" "$PROJECT_ROOT" "$MODE" "$@"
}
if [ -n "$FROM" ]; then
    run_strings from "$FROM"
else
    run_strings args "${TRIPLES[@]}"
fi
