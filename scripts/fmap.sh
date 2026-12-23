#!/usr/bin/env bash
# =============================================================================
# fmap.sh — compact project map for orienting at the start of a session.
#
# The translation folder with its languages, then one line per feature: routes,
# optional layers (service/dto), module/barrel presence, whether the module is
# wired into DI and the router, and which other features it imports (through
# their barrels). Read-only, text-based: it reads `// fgen:`-style wiring and
# import lines, not the analyzer, so treat it as orientation, not proof
# (architecture_test.dart is the gate).
#
# Usage: ./scripts/fmap.sh            # overview, one line per feature
#        ./scripts/fmap.sh <feature>  # one feature: routes, consumers, tests
#                                     # and a ready-to-run test command
#                                     # (via fdeps.py, needs `uv`)
#        ./scripts/fmap.sh <feature> --api  # the feature's public contracts
#                                     # (what its barrel exports), via
#                                     # `fdart.dart api`; unknown feature: exit 2
# =============================================================================
set -euo pipefail

# -- Help (before anything else runs) --
for arg in "$@"; do
  case "$arg" in
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/fmap.sh                   the project: core, translations, one
                                           line per feature
       ./scripts/fmap.sh <feature>         its routes, consumers, tests and a
                                           test command
       ./scripts/fmap.sh <feature> --api   its public contracts

Read-only. With a feature it needs uv; unknown feature: exit 2.
USAGE
      exit 0 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT=""
dir="$PWD"
while [[ "$dir" != "/" ]]; do
  [[ -f "$dir/pubspec.yaml" ]] && PROJECT_ROOT="$dir" && break
  dir="$(dirname "$dir")"
done
if [[ -z "$PROJECT_ROOT" ]]; then
  if [[ -f create_project.dart ]]; then
    echo "FlutterForge template repository: no app here. Gate: ./scripts/verify_template.sh. Layout: template-README.md."
    exit 0
  fi
  echo "Could not find pubspec.yaml."
  exit 1
fi
cd "$PROJECT_ROOT"

API=0
FEATURE=""
for arg in "$@"; do
  case "$arg" in
    --api) API=1 ;;
    -*) echo "Usage: ./scripts/fmap.sh [feature [--api]]" >&2; exit 2 ;;
    *)
      if [[ -n "$FEATURE" ]]; then
        echo "Usage: ./scripts/fmap.sh [feature [--api]]" >&2
        exit 2
      fi
      FEATURE="$arg"
      ;;
  esac
done
if [[ "$API" -eq 1 && -z "$FEATURE" ]]; then
  echo "Usage: ./scripts/fmap.sh <feature> --api" >&2
  exit 2
fi
if [[ -n "$FEATURE" && "$API" -eq 1 ]]; then
  if [[ ! -d "lib/features/$FEATURE" ]]; then
    echo "fmap: unknown feature '$FEATURE'. Features: $(ls -d lib/features/*/ 2>/dev/null | xargs -n1 basename 2>/dev/null | tr '\n' ' ')" >&2
    exit 2
  fi
  if ! command -v uv >/dev/null 2>&1; then
    echo "fmap <feature> --api needs uv (fdart_run.py)." >&2
    exit 1
  fi
  exec uv run --no-project "$SCRIPT_DIR/internal/fdart_run.py" "$PROJECT_ROOT" api "$FEATURE"
fi
if [[ -n "$FEATURE" ]]; then
  if ! command -v uv >/dev/null 2>&1; then
    echo "fmap <feature> needs uv (fdeps.py)." >&2
    exit 1
  fi
  exec uv run --no-project "$SCRIPT_DIR/fdeps.py" graph --feature "$FEATURE"
fi

PACKAGE="$(grep -E '^name:' pubspec.yaml | head -n 1 | sed -E 's/^name:[[:space:]]*//')"
LOCATOR="lib/core/di/service_locator.dart"
ROUTER="lib/core/router/app_router.dart"
CONSTANTS="lib/core/router/route_constants.dart"
count() { find "$1" -name '*.dart' ! -name '*.g.dart' ! -name '*.freezed.dart' ! -path '*/generated/*' 2>/dev/null | wc -l | tr -d ' '; }

echo "$PACKAGE — lib: $(count lib) files, test: $(count test) files (excl. generated)"
echo "core: $(ls -d lib/core/*/ 2>/dev/null | xargs -n1 basename 2>/dev/null | tr '\n' ' ')"

# Where the texts are (l10n.yaml; Flutter's default folder is lib/l10n) and in
# which languages, the template's first.
if [[ -f l10n.yaml ]]; then
  l10n_value() { sed -nE "s/^$1:[[:space:]]*([^#]*).*/\\1/p" l10n.yaml | head -n 1 | tr -d "\"'\r" | sed -E 's/[[:space:]]+$//'; }
  arb_language() { basename "$1" | sed -E 's/^(.*_)?([a-z]{2,3}(_[A-Za-z0-9]+)*)\.arb$/\2/'; }
  ARB_DIR="$(l10n_value arb-dir)"; ARB_DIR="${ARB_DIR:-lib/l10n}"; ARB_DIR="${ARB_DIR%/}"
  TEMPLATE_ARB="$(l10n_value template-arb-file)"
  TEMPLATE_LANGUAGE="$(arb_language "${TEMPLATE_ARB:-app_en.arb}")"
  languages=""
  for arb in "$ARB_DIR"/*.arb; do
    [[ -f "$arb" ]] || continue
    language="$(arb_language "$arb")"
    [[ "$language" == "$TEMPLATE_LANGUAGE" ]] || languages="$languages, $language"
  done
  echo "translations: $ARB_DIR/*.arb — $TEMPLATE_LANGUAGE (template)$languages; add or change texts with ./scripts/fstr.sh"
fi

if [[ ! -d lib/features ]]; then
  echo "features: none"
  exit 0
fi

echo "features:"
for feature_dir in lib/features/*/; do
  f="$(basename "$feature_dir")"
  module="lib/features/$f/${f}_module.dart"
  flags=()
  [[ -f "lib/features/$f/$f.dart" ]] && flags+=("barrel")
  [[ -d "lib/features/$f/domain/services" ]] && flags+=("service")
  [[ -d "lib/features/$f/data/models" ]] && flags+=("dto")
  # A module with a presentation layer only: a standalone page, no data.
  [[ -f "lib/features/$f/${f}_module.dart" && ! -d "lib/features/$f/domain" && ! -d "lib/features/$f/data" \
    && ! -d "lib/features/$f/presentation/bloc" ]] && flags+=("screen-only")

  routes="-"
  wiring="no module"
  if [[ -f "$module" ]]; then
    register="$(grep -oE 'void register[A-Za-z0-9_]+Feature' "$module" | head -n 1 | sed 's/^void //')" || true
    routes_fn="$(grep -oE '^List<RouteBase> [A-Za-z0-9_]+Routes' "$module" | head -n 1 | sed 's/^List<RouteBase> //')" || true
    di="no"; nav="no"
    [[ -z "$register" ]] && di="-"  # routes-only module: nothing to register
    [[ -n "$register" ]] && grep -q "${register}(" "$LOCATOR" 2>/dev/null && di="yes"
    [[ -n "$routes_fn" ]] && grep -q "\.\.\.${routes_fn}(" "$ROUTER" 2>/dev/null && nav="yes"
    wiring="DI:$di router:$nav"
    paths=()
    while IFS= read -r constant; do
      [[ -z "$constant" ]] && continue
      path="$(grep -E "static const String ${constant} *=" "$CONSTANTS" 2>/dev/null | sed -E "s/.*= *'([^']*)'.*/\1/")" || true
      paths+=("${path:-$constant}")
    done < <(grep -oE 'Routes\.[A-Za-z0-9_]+' "$module" | sed 's/Routes\.//' | sort -u)
    [[ ${#paths[@]} -gt 0 ]] && routes="$(IFS=,; echo "${paths[*]}")"
  fi

  # Barrels of other features. A relative import counts when it climbs exactly
  # to lib/features/ from its own file (lib/features/a/b/c.dart: two levels).
  deps="$(grep -roE "features/[a-z0-9_]+/[a-z0-9_]+\.dart|['\"](\.\./)+[a-z0-9_]+/[a-z0-9_]+\.dart" "lib/features/$f" --include='*.dart' 2>/dev/null \
    | awk -v self="$f" '{
        at = index($0, ".dart:"); file = substr($0, 1, at + 4); uri = substr($0, at + 6)
        if (uri ~ /^features/ || gsub(/\.\.\//, "", uri) == split(file, dirs, "/") - 3) {
          n = split(uri, part, "/"); gsub(/[^a-z0-9_]/, "", part[n - 1]); sub(/\.dart$/, "", part[n])
          if (part[n] == part[n - 1] && part[n] != self) print part[n]
        }
      }' | sort -u | tr '\n' ',' | sed 's/,$//')" || true

  printf '  %-18s routes: %-16s %-18s %s%s\n' "$f" "$routes" "$wiring" \
    "$(IFS=' '; echo "${flags[*]:-}")" "${deps:+  uses: $deps}"
done
