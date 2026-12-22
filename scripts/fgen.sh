#!/usr/bin/env bash

# Generate new features' boilerplate following the FlutterForge clean
# architecture.
#
# Contract (documented in template-README.md):
#   fgen.sh <feature_name>                            # lean default
#   fgen.sh <feature_name> --with-service             # + domain coordination seam
#   fgen.sh <feature_name> --with-dto                 # + transport/domain split
#   fgen.sh <feature_name> --with-service --with-dto  # full layout
#   fgen.sh <feature_name> --screen-only              # page with no data
#   fgen.sh --batch features.yaml                     # several features, one wiring
#   fgen.sh <feature_name> --check                    # read-only integration check
#   fgen.sh --check                                   # ... of every feature
#
#   - Must run inside a FlutterForge application. The app root is resolved by
#     walking up from the current directory until a pubspec.yaml + lib/ pair
#     is found; there is no fallback project name.
#   - ONE pipeline serves one feature and a batch (a single invocation is a
#     batch of one):
#       1. validate everything, writing nothing (all errors are listed);
#       2. render every feature into an owned temporary directory and apply
#          ALL the wiring to staged copies of the wiring files;
#       3. publish: feature directories, then each wiring file
#          (scripts/internal/fgen_batch.py; a wiring file edited meanwhile
#          stops the run before anything is published);
#       4. ONE fstr.sh call with every localization key (one gen-l10n);
#       5. ONE fcodegen.sh --models, only when a feature has a model or DTO
#          (a batch of screen-only features skips build_runner);
#       6. ONE dart format and ONE dart analyze over the new directories and
#          the wired files.
#     After step 3 nothing is rolled back: if a later step fails, the
#     published, wired features are kept, the failure block says what is
#     missing and ends with `Next: ./scripts/fgen.sh --check`.
#   - --batch FILE reads `features:` from a YAML file (keys: name, screen_only,
#     service, dto; see scripts/internal/fgen_batch.py). It cannot be combined
#     with any other argument (usage error, exit 64). Batch only the features
#     the task implements.
#   - <feature_name> is snake_case or camelCase. It is normalized to
#     snake_case, then validated as a Dart identifier (rejects empty values,
#     separators, '..', punctuation, invalid starting characters,
#     leading/trailing/doubled underscores and Dart reserved identifiers).
#     Names whose generated classes clash with a type the feature imports
#     (image, page, form, failure, string, ...) are refused before writing,
#     via ONE analyzer probe holding every name.
#   - The LEAN DEFAULT generates only the layers a simple feature needs: domain
#     model (no JSON serialization), repository interface, placeholder data
#     source (returning the domain model directly), repository implementation
#     with typed results, cubit depending on the repository interface, state,
#     a single screen widget, and TWO tests: the feature's flow test through
#     its real wiring, and the screen's layout test (sizes, languages, 200 %
#     text, system bars). No repository/cubit/screen tests: add them when real
#     mapping, rules or interactions land (flutter-testing skill). The data
#     source placeholder is NOT a real transport schema — introduce
#     --with-dto when a real transport representation exists.
#   - --screen-only generates a standalone page with no data (help, legal,
#     about): `<f>_module.dart` with `<f>Routes(GetIt)` only (no register
#     function), a localized static screen (`<f>Title`, `<f>Body` keys), a
#     flow test that pumps the route through a real GoRouter, and a layout
#     test. No barrel,
#     repository, model, data source or cubit. Wired into the router and route
#     constants only (not service_locator.dart, not the DI smoke test).
#     Combined with --with-dto or --with-service it is a usage error (exit 64,
#     nothing written).
#   - --with-dto additionally generates the transport DTO (with JSON
#     serialization), the DTO→domain conversion, and one DTO mapping test.
#   - --with-service additionally generates a PLACEHOLDER domain service
#     between the cubit and the repository (no test until it has rules). The
#     placeholder must gain actual rules/coordination or be removed — a
#     forwarding service is not mandatory architecture.
#   - All output paths are computed before writing. The script refuses to run
#     if a feature's lib/ or test/ directory already exists (symlinks
#     included) — it never partially overwrites an existing feature.
#   - Screen localization keys are added through scripts/fstr.sh. Key
#     collisions are refused BEFORE anything is written (the ARB files are
#     checked up front; fstr's own collision check remains as a backstop).
#   - Output: one line per feature, then `FGEN ok features=N files=M
#     duration=...`; the full tool output is in the per-run log (fout.sh).

set -euo pipefail

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' # No Color
# Colours only on an interactive terminal: agents, pipes and CI get plain text
# (ANSI escapes are pure noise in a captured log). NO_COLOR is honoured too.
if [ ! -t 1 ] || [ -n "${NO_COLOR:-}" ]; then
  GREEN=''; BLUE=''; RED=''; NC=''
fi

err() {
    echo -e "${RED}Error: $*${NC}" >&2
}

usage() {
    echo "Usage: $0 <feature_name> [--with-service] [--with-dto | --screen-only]"
    echo "       $0 --batch <features.yaml>"
    echo ""
    echo "  (default)      lean layout: model, repository interface + impl,"
    echo "                 placeholder data source, cubit, screen, tests"
    echo "  --with-service insert a placeholder domain service (remove it or"
    echo "                 grow it into real coordination logic)"
    echo "  --with-dto     add a transport DTO with serialization and mapping"
    echo "  --screen-only  standalone page with no data (help, legal, about): module"
    echo "                 with its route, localized screen, flow test; no data layers"
    echo "                 (not combinable with --with-service / --with-dto)"
    echo "  --batch FILE   several features, wired once: FILE is YAML,"
    echo "                   features:"
    echo "                     - name: onboarding"
    echo "                       screen_only: true"
    echo "                     - name: authentication"
    echo "                       service: true"
    echo "                       dto: true"
    echo "                 (keys: name, screen_only, service, dto; no other argument)"
    echo ""
    echo "  --check        no generation: verify a feature's (or, with no name, every"
    echo "                 feature's) integration; usable alone only (exit 1 on a problem)"
    echo ""
    echo "Example: $0 user_profile"
    echo "Example: $0 auth --with-service --with-dto"
}

# --- 0. --check: read-only integration check, nothing is generated ----------------
# `fgen.sh <feature> --check` / `fgen.sh --check`: judged from resolved
# elements by scripts/internal/feature_check.py (fdart.dart feature-check).
# Combined with any other option, or with two names: usage error, exit 64.

CHECK_MODE=false
for arg in "$@"; do
    if [ "$arg" = "--check" ]; then
        CHECK_MODE=true
    fi
done
if [ "$CHECK_MODE" = true ]; then
    CHECK_FEATURE=""
    CHECK_NAMES=0
    for arg in "$@"; do
        case "$arg" in
            --check) ;;
            -*)
                err "--check cannot be combined with '$arg'."
                echo ""
                usage
                exit 64
                ;;
            *)
                CHECK_FEATURE="$arg"
                CHECK_NAMES=$((CHECK_NAMES + 1))
                ;;
        esac
    done
    if [ "$CHECK_NAMES" -gt 1 ]; then
        err "--check takes at most one feature name."
        echo ""
        usage
        exit 64
    fi
    CHECK_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/internal/feature_check.py"
    [ -f "$CHECK_SCRIPT" ] || { err "Feature check helper missing."; exit 1; }
    if [ -n "$CHECK_FEATURE" ]; then
        exec uv run --no-project "$CHECK_SCRIPT" "$CHECK_FEATURE"
    fi
    exec uv run --no-project "$CHECK_SCRIPT"
fi

# --- 1. Arguments ---------------------------------------------------------------
# Every feature of the run is one entry of the index-aligned F_* arrays (one
# entry for a single invocation, one per `features:` item for --batch).

BATCH_MODE=false
BATCH_FILE=""
for arg in "$@"; do
    if [ "$arg" = "--batch" ]; then
        BATCH_MODE=true
        if [ $# -ne 2 ] || [ "$1" != "--batch" ]; then
            err "--batch takes exactly one argument, the features file, and cannot be"
            err "combined with a feature name or any other option."
            echo ""
            usage
            exit 64
        fi
        BATCH_FILE="$2"
    fi
done

F_RAW=()
F_SCREEN=()
F_SERVICE=()
F_DTO=()

if [ "$BATCH_MODE" = true ]; then
    if [ -z "$BATCH_FILE" ] || [ "${BATCH_FILE#-}" != "$BATCH_FILE" ]; then
        err "--batch needs the path of a features file."
        exit 64
    fi
else
    if [ $# -lt 1 ]; then
        err "Feature name is required."
        echo ""
        usage
        exit 1
    fi

    FEATURE_NAME="$1"
    WITH_SERVICE=false
    WITH_DTO=false
    SCREEN_ONLY=false

    shift
    while [ $# -gt 0 ]; do
        case "$1" in
            --with-service)
                WITH_SERVICE=true
                ;;
            --with-dto)
                WITH_DTO=true
                ;;
            --screen-only)
                SCREEN_ONLY=true
                ;;
            *)
                err "Unknown option: '$1'."
                echo ""
                usage
                exit 1
                ;;
        esac
        shift
    done

    if [ "$SCREEN_ONLY" = true ] && { [ "$WITH_SERVICE" = true ] || [ "$WITH_DTO" = true ]; }; then
        err "--screen-only cannot be combined with --with-service or --with-dto:"
        err "a screen-only page has no repository, data source or cubit."
        echo ""
        usage
        exit 64
    fi

    if [ -z "$FEATURE_NAME" ]; then
        err "Feature name cannot be empty."
        exit 1
    fi
    F_RAW=("$FEATURE_NAME")
    F_SCREEN=("$SCREEN_ONLY")
    F_SERVICE=("$WITH_SERVICE")
    F_DTO=("$WITH_DTO")
fi

# --- 2. Resolve the application root ---------------------------------------------

APP_ROOT=""
dir="$PWD"
while [ "$dir" != "/" ]; do
    if [ -f "$dir/pubspec.yaml" ] && [ -d "$dir/lib" ]; then
        APP_ROOT="$dir"
        break
    fi
    dir="$(dirname "$dir")"
done

if [ -z "$APP_ROOT" ]; then
    err "No Flutter application found: looked for pubspec.yaml and lib/ in the"
    err "current directory and its ancestors."
    err "Run this script from inside a FlutterForge application."
    exit 1
fi

PROJECT_NAME="$(grep -E '^name:' "$APP_ROOT/pubspec.yaml" | head -n 1 | sed -E 's/^name:[[:space:]]*//' | tr -d "\"' " || true)"
if [ -z "$PROJECT_NAME" ]; then
    err "Could not read a package name from '$APP_ROOT/pubspec.yaml'."
    exit 1
fi

# Templates, renderer and helpers are explicit shipped assets.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_DIR="$SCRIPT_DIR/feature_templates"
for template in barrel.dart.tpl module.dart.tpl flow_test.dart.tpl domain_model.dart.tpl repository_contract.dart.tpl domain_service.dart.tpl remote_datasource.dart.tpl dto.dart.tpl repository_impl_imports.dart.tpl repository_impl_dto_import.dart.tpl repository_impl_body.dart.tpl state.dart.tpl cubit.dart.tpl screen.dart.tpl dto_test.dart.tpl module_screen_only.dart.tpl screen_static.dart.tpl flow_test_static.dart.tpl layout_test.dart.tpl layout_test_static.dart.tpl; do
    if [ ! -f "$TEMPLATE_DIR/$template" ]; then
        err "Required feature template missing: $template"
        exit 1
    fi
done
[ -f "$SCRIPT_DIR/render_feature.py" ] || { err "Feature renderer missing."; exit 1; }
[ -f "$SCRIPT_DIR/fwire.py" ] || { err "Feature wiring helper missing."; exit 1; }
[ -f "$SCRIPT_DIR/internal/fgen_batch.py" ] || { err "Batch helper (internal/fgen_batch.py) missing."; exit 1; }
[ -f "$SCRIPT_DIR/fcodegen.sh" ] && [ -f "$SCRIPT_DIR/fout.sh" ] || { err "Code generation helper (fcodegen.sh / fout.sh) missing."; exit 1; }
BATCH_PY="$SCRIPT_DIR/internal/fgen_batch.py"

# --- 2b. --batch: read the features file ----------------------------------------

if [ "$BATCH_MODE" = true ]; then
    BATCH_ROWS="$(uv run --no-project --with 'pyyaml>=6' "$BATCH_PY" parse "$BATCH_FILE")" && BATCH_STATUS=0 || BATCH_STATUS=$?
    if [ "$BATCH_STATUS" -ne 0 ]; then
        exit "$BATCH_STATUS"
    fi
    # One row per feature: "<screen_only> <service> <dto> <name>" (flags 0/1).
    while read -r row_screen row_service row_dto row_name; do
        F_RAW+=("$row_name")
        F_SCREEN+=("$([ "$row_screen" = 1 ] && echo true || echo false)")
        F_SERVICE+=("$([ "$row_service" = 1 ] && echo true || echo false)")
        F_DTO+=("$([ "$row_dto" = 1 ] && echo true || echo false)")
    done <<< "$BATCH_ROWS"
fi
FEATURE_COUNT=${#F_RAW[@]}

# --- 3. Name helpers ---------------------------------------------------------------

# Helper to convert snake_case to PascalCase
to_pascal() {
    printf '%s' "$1" | awk -F_ '{for(i=1;i<=NF;i++){$i=toupper(substr($i,1,1)) substr($i,2)}}1' OFS=""
}

# Helper to convert snake_case to camelCase
to_camel() {
    local pascal
    pascal="$(to_pascal "$1")"
    printf '%s%s' "$(printf '%s' "${pascal:0:1}" | tr '[:upper:]' '[:lower:]')" "${pascal:1}"
}

DART_RESERVED_IDENTIFIERS="abstract as assert async await break case catch class const continue covariant default deferred do dynamic else enum export extends extension external factory false final finally for get hide if implements import in interface is late library mixin new null on operator part required rethrow return sealed set show static super switch sync this throw true try typedef var void while with yield"

# The class names a feature generates (checked against imported types).
generated_types() {
    local p="$1"
    echo "$p ${p}Cubit ${p}State ${p}Screen ${p}Repository I${p}Repository ${p}RemoteDataSource I${p}RemoteDataSource ${p}Dto ${p}Service"
}

# --- 4. Phase 1: validate EVERY feature before anything is written -----------------
# Errors are printed as they are found and the run goes on to the next check, so
# one invocation lists them all. Nothing is staged, published or generated.

PROBE_FILE=""
STAGE_ROOT=""
cleanup() {
    [ -z "$PROBE_FILE" ] || rm -f "$PROBE_FILE"
    [ -z "$STAGE_ROOT" ] || rm -rf "$STAGE_ROOT"
}
trap cleanup EXIT

F_SNAKE=()
F_PASCAL=()
F_CAMEL=()
F_OK=()
SEEN_SNAKES=" "
VALIDATION_FAILED=false

i=0
while [ "$i" -lt "$FEATURE_COUNT" ]; do
    raw="${F_RAW[$i]}"
    # Convert feature name to snake_case (preserves existing snake_case, normalizes camelCase)
    snake="$(printf '%s' "$raw" | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g' | tr '[:upper:]' '[:lower:]')"
    F_SNAKE+=("$snake")
    F_PASCAL+=("")
    F_CAMEL+=("")
    F_OK+=(0)
    ok=true

    if [ -z "$raw" ]; then
        err "Feature name cannot be empty."
        ok=false
    # Underscores only BETWEEN words: a leading, trailing or doubled underscore
    # would vanish from the camelCase/PascalCase identifiers (e.g. 'new_' becomes
    # the reserved word 'new' in route_constants.dart).
    elif ! printf '%s' "$snake" | grep -Eq '^[a-z][a-z0-9]*(_[a-z0-9]+)*$'; then
        err "'$raw' is not a valid feature name (normalized: '$snake')."
        err "Use snake_case or camelCase: lowercase letters, digits and single"
        err "underscores between words, starting with a letter. Empty names, path"
        err "separators, '..', punctuation, invalid starting characters and"
        err "leading/trailing/doubled underscores are rejected."
        ok=false
    else
        for reserved in $DART_RESERVED_IDENTIFIERS; do
            if [ "$snake" = "$reserved" ]; then
                err "'$snake' is a Dart reserved identifier and cannot be used as a feature name."
                ok=false
            fi
        done
        case "$SEEN_SNAKES" in
            *" $snake "*)
                err "Feature '$snake' appears more than once in the batch (after normalization: '$raw')."
                ok=false
                ;;
        esac
        SEEN_SNAKES="$SEEN_SNAKES$snake "
    fi

    if [ "$ok" = true ]; then
        pascal="$(to_pascal "$snake")"
        camel="$(to_camel "$snake")"
        F_PASCAL[$i]="$pascal"
        F_CAMEL[$i]="$camel"

        # Two different snake_case names can give the same camelCase/PascalCase
        # identifiers ('step_2' and 'step2' are both Routes.step2, step2Title...).
        j=0
        while [ "$j" -lt "$i" ]; do
            if [ "${F_CAMEL[$j]}" = "$camel" ] && [ "${F_SNAKE[$j]}" != "$snake" ]; then
                err "'$snake' and '${F_SNAKE[$j]}' produce the same identifiers ($camel):"
                err "the route constant, DI function and localization keys would collide."
                ok=false
            fi
            j=$((j + 1))
        done

        # Localization keys the generated screen references; fstr.sh refuses keys
        # that already exist, but only AFTER publishing: check the ARB files now.
        second_key="${camel}Data"
        if [ "${F_SCREEN[$i]}" = true ]; then
            second_key="${camel}Body"
        fi

        # Refuse existing targets (symlinks included).
        for target in "$APP_ROOT/lib/features/$snake" "$APP_ROOT/test/features/$snake"; do
            if [ -L "$target" ]; then
                err "Refusing to generate: '$target' exists and is a symlink."
                err "fgen never modifies an existing feature. Remove it or choose another name."
                ok=false
            elif [ -e "$target" ]; then
                err "Refusing to generate: '$target' already exists."
                err "fgen never modifies an existing feature. Remove it or choose another name."
                ok=false
            fi
        done

        for arb in "$APP_ROOT/lib/core/l10n/app_localizations_en.arb" \
                   "$APP_ROOT/lib/core/l10n/app_localizations_fr.arb"; do
            for key in "${camel}Title" "$second_key"; do
                if [ -f "$arb" ] && grep -Eq "\"${key}\"[[:space:]]*:" "$arb"; then
                    err "Refusing to generate: localization key '$key' already exists in"
                    err "$arb."
                    err "fgen never overwrites localization keys. Choose another feature"
                    err "name or rename the key, then re-run."
                    ok=false
                fi
            done
        done

        # Refuse a route-constant collision or a missing `// fgen:` marker.
        fwire_flags=()
        if [ "${F_SCREEN[$i]}" = true ]; then
            fwire_flags=(--screen-only)
        fi
        uv run --no-project "$SCRIPT_DIR/fwire.py" ${fwire_flags[@]+"${fwire_flags[@]}"} check "$APP_ROOT" "$snake" "$pascal" "$camel" "$PROJECT_NAME" && check_status=0 || check_status=$?
        if [ "$check_status" -eq 3 ]; then
            err "Refusing to generate '$snake': restore the markers above, then re-run."
            ok=false
        elif [ "$check_status" -ne 0 ]; then
            err "Refusing to generate '$snake': choose another feature name."
            ok=false
        fi
    fi

    if [ "$ok" = true ]; then
        F_OK[$i]=1
    else
        VALIDATION_FAILED=true
    fi
    i=$((i + 1))
done

# --- 4b. Refuse names whose generated classes clash with imported types ------------
# A feature declares `<Pascal>`, `<Pascal>Cubit`, `<Pascal>Screen`, ... next
# to imports of dart:core, material_ui, flutter_bloc, fpdart, the test packages
# and the app's core. A name such as `image`, `page`, `form` or `failure` would
# produce an ambiguous or shadowed type and a feature that does not compile.
# ONE probe library with the same imports and every feature's types asks the
# analyzer which of those names already resolve; any that do means a clash.
# Fails open (skipped) when the analyzer cannot run — the post-generation
# analysis below still guards.
PROBE_TYPES=""
i=0
while [ "$i" -lt "$FEATURE_COUNT" ]; do
    if [ "${F_OK[$i]}" = 1 ]; then
        PROBE_TYPES="$PROBE_TYPES $(generated_types "${F_PASCAL[$i]}")"
    fi
    i=$((i + 1))
done
if [ -n "$PROBE_TYPES" ] && command -v dart &> /dev/null; then
    PROBE_FILE="$APP_ROOT/lib/fgen_name_probe_$$.dart"
    {
        echo "// ignore_for_file: type=lint, unused_import, depend_on_referenced_packages"
        for uri in dart:async package:bloc_test/bloc_test.dart package:flutter/widgets.dart \
            package:flutter_bloc/flutter_bloc.dart package:flutter_test/flutter_test.dart \
            package:fpdart/fpdart.dart package:freezed_annotation/freezed_annotation.dart \
            package:get_it/get_it.dart package:go_router/go_router.dart \
            package:material_ui/material_ui.dart package:mocktail/mocktail.dart; do
            echo "import '$uri';"
        done
        for core in core/bloc/close_safe.dart core/bloc/latest_request_wins.dart core/errors/exception_mapper.dart \
            core/l10n/app_localization_delegates.dart core/l10n/failure_localization.dart \
            core/l10n/generated/app_localizations.dart core/models/failure.dart \
            core/router/route_constants.dart; do
            if [ -f "$APP_ROOT/lib/$core" ]; then
                echo "import 'package:$PROJECT_NAME/$core';"
            fi
        done
        echo "void fgenNameProbe() {"
        for type_name in $PROBE_TYPES; do
            echo "  $type_name;"
        done
        echo "}"
    } > "$PROBE_FILE"
    PROBE_OUTPUT="$( (cd "$APP_ROOT" && dart analyze --format=machine "$PROBE_FILE") 2>&1 || true)"
    rm -f "$PROBE_FILE"
    PROBE_FILE=""
    # Only trust the probe when the analyzer actually ran on it: every
    # non-clashing name is reported as an undefined identifier.
    UNDEFINED_LINES="$(grep "UNDEFINED_IDENTIFIER" <<< "$PROBE_OUTPUT" || true)"
    if [ -n "$UNDEFINED_LINES" ]; then
        i=0
        while [ "$i" -lt "$FEATURE_COUNT" ]; do
            if [ "${F_OK[$i]}" = 1 ]; then
                CLASHES=""
                for type_name in $(generated_types "${F_PASCAL[$i]}"); do
                    if ! grep -q "'$type_name'" <<< "$UNDEFINED_LINES"; then
                        CLASHES="$CLASHES $type_name"
                    fi
                done
                if [ -n "$CLASHES" ]; then
                    err "Refusing to generate '${F_SNAKE[$i]}': these generated class names already"
                    err "exist in libraries the feature imports (Dart SDK, Flutter, packages or core):"
                    err " $CLASHES"
                    err "The feature would not compile. Choose a more specific name"
                    err "(e.g. '${F_SNAKE[$i]}_item' or 'user_${F_SNAKE[$i]}')."
                    F_OK[$i]=0
                    VALIDATION_FAILED=true
                fi
            fi
            i=$((i + 1))
        done
    fi
fi

if [ "$VALIDATION_FAILED" = true ]; then
    if [ "$FEATURE_COUNT" -gt 1 ]; then
        err "Nothing was written: fix the errors above, then re-run."
    fi
    exit 1
fi

# --- 5. Phase 2: render every feature into an owned temporary directory -------------

. "$SCRIPT_DIR/fout.sh"
fout_init FGEN "$APP_ROOT"

mkdir -p "$APP_ROOT/.dart_tool"
STAGE_ROOT="$(mktemp -d "$APP_ROOT/.dart_tool/flutterforge-fgen.XXXXXX")"

# Rendering is queued and done by ONE renderer process (see step 5b): a job
# is "mode output template pair-count key value...", NUL-separated.
render_job() {
    local mode="$1" output="$2" template="$3"
    shift 3
    printf '%s\0' "$mode" "$output" "$TEMPLATE_DIR/$template" "$(( $# / 2 ))" "$@" >> "$STAGE_ROOT/render.jobs"
}

# Queues the render jobs of feature $1 (an index into the F_* arrays) into the
# stage directory STAGE_ROOT/f<index>.
queue_feature() {
    local idx="$1"
    local FEATURE_SNAKE="${F_SNAKE[$idx]}"
    local FEATURE_PASCAL="${F_PASCAL[$idx]}"
    local FEATURE_CAMEL="${F_CAMEL[$idx]}"
    local SCREEN_ONLY="${F_SCREEN[$idx]}"
    local WITH_SERVICE="${F_SERVICE[$idx]}"
    local WITH_DTO="${F_DTO[$idx]}"
    local L10N_TITLE_KEY="${FEATURE_CAMEL}Title"
    local L10N_DATA_KEY="${FEATURE_CAMEL}Data"
    local L10N_BODY_KEY="${FEATURE_CAMEL}Body"
    local L10N_TITLE_FR="Exemple $FEATURE_PASCAL"
    local L10N_TITLE_EN="$FEATURE_PASCAL example"
    local L10N_SECOND_KEY="$L10N_DATA_KEY"
    local L10N_SECOND_FR="Données : {name}"
    local L10N_SECOND_EN="Data: {name}"
    if [ "$SCREEN_ONLY" = true ]; then
        L10N_SECOND_KEY="$L10N_BODY_KEY"
        L10N_SECOND_FR="Texte de la page $FEATURE_PASCAL."
        L10N_SECOND_EN="$FEATURE_PASCAL page text."
    fi
    # The keys the screen references, added in ONE fstr call after publication.
    L10N_ARGS+=("$L10N_TITLE_KEY" "$L10N_TITLE_FR" "$L10N_TITLE_EN" "$L10N_SECOND_KEY" "$L10N_SECOND_FR" "$L10N_SECOND_EN")
    # The same keys per feature, for the report of a publication that stops partway.
    printf '%s\t%s\t%s\t%s\n' "$FEATURE_SNAKE" "$L10N_TITLE_KEY" "$L10N_TITLE_FR" "$L10N_TITLE_EN" >> "$STAGE_ROOT/l10n.tsv"
    printf '%s\t%s\t%s\t%s\n' "$FEATURE_SNAKE" "$L10N_SECOND_KEY" "$L10N_SECOND_FR" "$L10N_SECOND_EN" >> "$STAGE_ROOT/l10n.tsv"

    local STAGE_LIB="$STAGE_ROOT/f$idx/lib/features/$FEATURE_SNAKE"
    local STAGE_TEST="$STAGE_ROOT/f$idx/test/features/$FEATURE_SNAKE"

# NOTE: every path is quoted and passed as a single argument. Do NOT collect
# the optional directories into an unquoted variable for word splitting — an
# app root containing spaces would silently create wrong directories and the
# later template writes would fail with "No such file or directory".
mkdir -p "$STAGE_LIB/presentation/screens" "$STAGE_TEST"
if [ "$SCREEN_ONLY" != true ]; then
    mkdir -p \
        "$STAGE_LIB/data/datasources" \
        "$STAGE_LIB/data/repositories" \
        "$STAGE_LIB/domain/models" \
        "$STAGE_LIB/domain/repositories" \
        "$STAGE_LIB/presentation/bloc"
fi
if [ "$WITH_DTO" = true ]; then
    mkdir -p "$STAGE_LIB/data/models" "$STAGE_TEST/data/models"
fi
if [ "$WITH_SERVICE" = true ]; then
    mkdir -p "$STAGE_LIB/domain/services"
fi


# --- 6-18b (screen-only). A standalone page: route module, static screen, flow test.
if [ "$SCREEN_ONLY" = true ]; then
    render_job w "$STAGE_LIB/${FEATURE_SNAKE}_module.dart" module_screen_only.dart.tpl FEATURE_CAMEL "$FEATURE_CAMEL" FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE"
    render_job w "$STAGE_LIB/presentation/screens/${FEATURE_SNAKE}_screen.dart" screen_static.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" L10N_BODY_KEY "$L10N_BODY_KEY" L10N_TITLE_KEY "$L10N_TITLE_KEY"
    render_job w "$STAGE_TEST/${FEATURE_SNAKE}_flow_test.dart" flow_test_static.dart.tpl FEATURE_CAMEL "$FEATURE_CAMEL" FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE" L10N_BODY_KEY "$L10N_BODY_KEY" L10N_TITLE_KEY "$L10N_TITLE_KEY" PROJECT_NAME "$PROJECT_NAME"
    if [ "$LAYOUT_TESTS" = true ]; then
        render_job w "$STAGE_TEST/${FEATURE_SNAKE}_layout_test.dart" layout_test_static.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE" PROJECT_NAME "$PROJECT_NAME"
    fi
else
# --- 6. Domain Layer: Model (Freezed, lean: no JSON serialization) -------------------
# The domain model is the app's representation. Without --with-dto there is no
# transport schema to serialize against, so no fromJson/$...g.dart is emitted;
# add one only when the domain model itself must cross a persistence boundary.
render_job w "$STAGE_LIB/domain/models/${FEATURE_SNAKE}.dart" domain_model.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE"

# --- 6b. Public barrel: the only file other features may import -------------
BARREL_SERVICE_EXPORT=""
if [ "$WITH_SERVICE" = true ]; then
    BARREL_SERVICE_EXPORT="export 'domain/services/${FEATURE_SNAKE}_service.dart';"
fi
render_job w "$STAGE_LIB/${FEATURE_SNAKE}.dart" barrel.dart.tpl BARREL_SERVICE_EXPORT "$BARREL_SERVICE_EXPORT" FEATURE_SNAKE "$FEATURE_SNAKE"

# --- 7. Domain Layer: Repository Interface ---
render_job w "$STAGE_LIB/domain/repositories/${FEATURE_SNAKE}_repository.dart" repository_contract.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE"

# --- 8. Domain Layer: Service (only with --with-service) ------------------------------
if [ "$WITH_SERVICE" = true ]; then
    render_job w "$STAGE_LIB/domain/services/${FEATURE_SNAKE}_service.dart" domain_service.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE"
fi

# --- 9. Data Layer: Data Source (interface + placeholder implementation) --------------
# The data source is the external-I/O seam. Without --with-dto the placeholder
# returns the DOMAIN model directly: there is no transport schema yet, so do
# not pretend this represents one. When a real transport appears, regenerate
# the layer with --with-dto or hand-write the DTO/conversion.
DATA_SOURCE_RETURN_TYPE="${FEATURE_PASCAL}"
DATA_SOURCE_CONSTRUCTION="const ${FEATURE_PASCAL}(id: '1', name: 'Placeholder')"
DATA_SOURCE_IMPORTS="import '../../domain/models/${FEATURE_SNAKE}.dart';"
DATA_SOURCE_RETURN_DOC="// Returns the domain model directly: the lean layout has no transport
    // representation. Replace this placeholder with real I/O (http, dio, a
    // database) when the feature gains an actual external dependency."
if [ "$WITH_DTO" = true ]; then
    DATA_SOURCE_RETURN_TYPE="${FEATURE_PASCAL}Dto"
    DATA_SOURCE_CONSTRUCTION="const ${FEATURE_PASCAL}Dto(id: '1', name: 'Placeholder')"
    DATA_SOURCE_IMPORTS="import '../models/${FEATURE_SNAKE}_dto.dart';"
    DATA_SOURCE_RETURN_DOC="// Returns the transport DTO; the repository maps it to the domain model
    // inside its guarded boundary."
fi
render_job w "$STAGE_LIB/data/datasources/${FEATURE_SNAKE}_remote_datasource.dart" remote_datasource.dart.tpl DATA_SOURCE_CONSTRUCTION "$DATA_SOURCE_CONSTRUCTION" DATA_SOURCE_IMPORTS "$DATA_SOURCE_IMPORTS" DATA_SOURCE_RETURN_DOC "$DATA_SOURCE_RETURN_DOC" DATA_SOURCE_RETURN_TYPE "$DATA_SOURCE_RETURN_TYPE" FEATURE_PASCAL "$FEATURE_PASCAL"

# --- 10. Data Layer: DTO (only with --with-dto) ---------------------------------------
if [ "$WITH_DTO" = true ]; then
    render_job w "$STAGE_LIB/data/models/${FEATURE_SNAKE}_dto.dart" dto.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE"
fi

# --- 11. Data Layer: Repository Implementation -----------------------------------------
# Always uses typed results and the shared exception mapper; the DTO→domain
# conversion (when present) stays inside the guarded boundary so malformed
# payloads become typed failures instead of escaping exceptions.
REPO_BODY_LINES="      final ${FEATURE_PASCAL} data = await _dataSource.getData();"
if [ "$WITH_DTO" = true ]; then
    REPO_BODY_LINES="      final ${FEATURE_PASCAL}Dto dto = await _dataSource.getData();
      // DTO conversion stays inside the guarded boundary: malformed payloads
      // become a typed failure instead of escaping as an exception.
      final ${FEATURE_PASCAL} data = dto.toDomain();"
fi
render_job w "$STAGE_LIB/data/repositories/${FEATURE_SNAKE}_repository_impl.dart" repository_impl_imports.dart.tpl FEATURE_SNAKE "$FEATURE_SNAKE"
if [ "$WITH_DTO" = true ]; then
    render_job a "$STAGE_LIB/data/repositories/${FEATURE_SNAKE}_repository_impl.dart" repository_impl_dto_import.dart.tpl FEATURE_SNAKE "$FEATURE_SNAKE"
fi
render_job a "$STAGE_LIB/data/repositories/${FEATURE_SNAKE}_repository_impl.dart" repository_impl_body.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" REPO_BODY_LINES "$REPO_BODY_LINES"

# --- 12. Presentation Layer: State ---
render_job w "$STAGE_LIB/presentation/bloc/${FEATURE_SNAKE}_state.dart" state.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE"

# --- 13. Presentation Layer: Cubit ------------------------------------------------------
# The cubit depends on the repository interface directly (lean default) or on
# the domain service (--with-service) — never on another cubit.
CUBIT_DEP_TYPE="${FEATURE_PASCAL}Repository"
CUBIT_DEP_IMPORT="'../../domain/repositories/${FEATURE_SNAKE}_repository.dart'"
if [ "$WITH_SERVICE" = true ]; then
    CUBIT_DEP_TYPE="${FEATURE_PASCAL}Service"
    CUBIT_DEP_IMPORT="'../../domain/services/${FEATURE_SNAKE}_service.dart'"
fi
render_job w "$STAGE_LIB/presentation/bloc/${FEATURE_SNAKE}_cubit.dart" cubit.dart.tpl CUBIT_DEP_IMPORT "$CUBIT_DEP_IMPORT" CUBIT_DEP_TYPE "$CUBIT_DEP_TYPE" FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE"

# --- 13b. Feature module: the feature's registrations and routes -----------------
MODULE_SERVICE_IMPORT=""
MODULE_SERVICE_REGISTRATION=""
if [ "$WITH_SERVICE" = true ]; then
    MODULE_SERVICE_IMPORT="import 'domain/services/${FEATURE_SNAKE}_service.dart';
"
    MODULE_SERVICE_REGISTRATION="  getIt.registerLazySingleton<${FEATURE_PASCAL}Service>(
    () => ${FEATURE_PASCAL}Service(getIt<${FEATURE_PASCAL}Repository>()),
  );
"
fi
render_job w "$STAGE_LIB/${FEATURE_SNAKE}_module.dart" module.dart.tpl CUBIT_DEP_TYPE "$CUBIT_DEP_TYPE" FEATURE_CAMEL "$FEATURE_CAMEL" FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE" MODULE_SERVICE_IMPORT "$MODULE_SERVICE_IMPORT" MODULE_SERVICE_REGISTRATION "$MODULE_SERVICE_REGISTRATION"

# --- 14. Presentation Layer: Screen ------------------------------------------------------
# A single screen widget: it has one responsibility (render the load
# lifecycle), so there is no Screen→View forwarding pair. The route provides
# the cubit; the screen is a pure consumer.
render_job w "$STAGE_LIB/presentation/screens/${FEATURE_SNAKE}_screen.dart" screen.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE" L10N_DATA_KEY "$L10N_DATA_KEY" L10N_TITLE_KEY "$L10N_TITLE_KEY"

# --- 15. Tests: one flow test (18b) and one layout test (18c) per feature, plus
# the DTO mapping test with --with-dto. No repository/cubit/screen/service tests are generated: on a
# placeholder feature they would re-test the same success and failure paths the
# flow test covers, and the shared exception mapper and LatestRequestWins are
# tested once in core. Add them when real mapping, rules or interactions land.

# --- 16. Test Layer: DTO Mapping Test (only with --with-dto) -------------------------------
if [ "$WITH_DTO" = true ]; then
    render_job w "$STAGE_TEST/data/models/${FEATURE_SNAKE}_dto_test.dart" dto_test.dart.tpl FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE" PROJECT_NAME "$PROJECT_NAME"
fi

# --- 18b. Test Layer: Flow test through the module's real wiring ----------------
# Success, then a timeout localized as a network failure whose retry shows the
# spinner (not the stale error) until a held response completes — through the
# real registrations, route, repository, cubit and screen.
FLOW_TEST_DATA_IMPORT="package:$PROJECT_NAME/features/$FEATURE_SNAKE/domain/models/${FEATURE_SNAKE}.dart"
FLOW_TEST_DATA="const ${FEATURE_PASCAL}(id: '1', name: 'Flow')"
if [ "$WITH_DTO" = true ]; then
    FLOW_TEST_DATA_IMPORT="package:$PROJECT_NAME/features/$FEATURE_SNAKE/data/models/${FEATURE_SNAKE}_dto.dart"
    FLOW_TEST_DATA="const ${FEATURE_PASCAL}Dto(id: '1', name: 'Flow')"
fi
LAYOUT_TEST_DATA="const ${DATA_SOURCE_RETURN_TYPE}(id: '1', name: 'A name long enough to wrap on a small phone')"
render_job w "$STAGE_TEST/${FEATURE_SNAKE}_flow_test.dart" flow_test.dart.tpl DATA_SOURCE_RETURN_TYPE "$DATA_SOURCE_RETURN_TYPE" FEATURE_CAMEL "$FEATURE_CAMEL" FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE" FLOW_TEST_DATA "$FLOW_TEST_DATA" FLOW_TEST_DATA_IMPORT "$FLOW_TEST_DATA_IMPORT" L10N_DATA_KEY "$L10N_DATA_KEY" PROJECT_NAME "$PROJECT_NAME"

# --- 18c. Test Layer: Layout test of the screen ---------------------------------
# Skipped in an app that has no layout helper, or one older than `screens`.
if [ "$LAYOUT_TESTS" = true ]; then
    render_job w "$STAGE_TEST/${FEATURE_SNAKE}_layout_test.dart" layout_test.dart.tpl DATA_SOURCE_RETURN_TYPE "$DATA_SOURCE_RETURN_TYPE" FEATURE_PASCAL "$FEATURE_PASCAL" FEATURE_SNAKE "$FEATURE_SNAKE" FLOW_TEST_DATA_IMPORT "$FLOW_TEST_DATA_IMPORT" LAYOUT_TEST_DATA "$LAYOUT_TEST_DATA" PROJECT_NAME "$PROJECT_NAME"
fi

fi
}

LAYOUT_TESTS=false
if grep -q 'get screens' "$APP_ROOT/test/support/layout_matrix.dart" 2>/dev/null; then
    LAYOUT_TESTS=true
else
    echo "No layout test: test/support/layout_matrix.dart is missing or older than this script (flutterforge-upgrade skill)."
fi

L10N_ARGS=()
i=0
while [ "$i" -lt "$FEATURE_COUNT" ]; do
    queue_feature "$i"
    i=$((i + 1))
done

# --- 5b. Render every queued file in one process (nothing written on error) ---------
if ! uv run --no-project "$SCRIPT_DIR/render_feature.py" --batch "$STAGE_ROOT/render.jobs"; then
    err "Rendering failed; nothing was published."
    exit 1
fi

# --- 6. Phase 2b + 3: stage ALL the wiring, then publish under control -------------
# fgen_batch.py applies every feature's wiring to staged copies of the wiring
# files, compares their hashes again (a concurrent edit publishes nothing),
# moves each feature directory into place, then replaces each wiring file. Its
# report (one line per feature) is printed on success; on an I/O error it
# prints what is in place, per feature, and fails.

PUBLISH_ARGS=(publish --app "$APP_ROOT" --stage "$STAGE_ROOT" --project "$PROJECT_NAME" --log "$FOUT_LOG" --l10n-file "$STAGE_ROOT/l10n.tsv")
i=0
while [ "$i" -lt "$FEATURE_COUNT" ]; do
    PUBLISH_ARGS+=(--feature "${F_SNAKE[$i]},${F_PASCAL[$i]},${F_CAMEL[$i]},$([ "${F_SCREEN[$i]}" = true ] && echo 1 || echo 0)")
    i=$((i + 1))
done
uv run --no-project "$BATCH_PY" "${PUBLISH_ARGS[@]}" > "$STAGE_ROOT/report.txt" || {
    # fgen_batch.py already printed the failure block (stderr) and logged it.
    cat "$STAGE_ROOT/report.txt" >&2
    exit 1
}

PUBLISHED_FILES=0
WIRED_FILES=()
while IFS= read -r line; do
    case "$line" in
        files=*) PUBLISHED_FILES="${line#files=}" ;;
        wired:\ *) WIRED_FILES+=("$APP_ROOT/${line#wired: }") ;;
    esac
done < "$STAGE_ROOT/result.txt"
cat "$STAGE_ROOT/report.txt"
WIRED_LIST=""
for w in ${WIRED_FILES[@]+"${WIRED_FILES[@]}"}; do
    WIRED_LIST="${WIRED_LIST:+$WIRED_LIST, }${w#$APP_ROOT/}"
done
echo "Wired: $WIRED_LIST"

# --- 7. From here on the features are published AND wired: a failing step keeps
# them (nothing is rolled back) and says what is missing.

PUBLISHED_NAMES=""
HAS_MODELS=false
NEW_DIRS=()
i=0
while [ "$i" -lt "$FEATURE_COUNT" ]; do
    PUBLISHED_NAMES="${PUBLISHED_NAMES:+$PUBLISHED_NAMES, }${F_SNAKE[$i]}"
    if [ "${F_SCREEN[$i]}" != true ]; then
        HAS_MODELS=true
    fi
    NEW_DIRS+=("$APP_ROOT/lib/features/${F_SNAKE[$i]}" "$APP_ROOT/test/features/${F_SNAKE[$i]}")
    i=$((i + 1))
done

# fgen_fail <step> <note> <rerun command or ""> <extractor> [extractor args]
# The fout_fail block, plus what is in place and the command to re-run.
fgen_fail() {
    local step="$1" note="$2" rerun="$3" extractor="$4"
    shift 4
    {
        printf '%b%s failed step=%s%b\n' "$FOUT_RED" "$FOUT_NAME" "$step" "$FOUT_NC"
        printf '%s\n' "$note"
        "$extractor" "$@" | head -n 30 | sed "s#$FOUT_ROOT/##g"
        if [ -n "$rerun" ]; then
            printf 'Re-run: %s\n' "$rerun"
        fi
        printf 'Next: ./scripts/fgen.sh --check\n'
        printf 'Log: %s\n' "$FOUT_LOG"
    } >&2
    rm -f "$FOUT_STEP_OUT"
    exit 1
}

# --- 8. Phase 4: localization keys, ONE fstr call (one gen-l10n) ---------------------

FSTR="$APP_ROOT/scripts/fstr.sh"
# The exact command to run again: keys bare, texts in double quotes.
FSTR_RERUN="bash scripts/fstr.sh"
n=0
for arg in ${L10N_ARGS[@]+"${L10N_ARGS[@]}"}; do
    if [ $((n % 3)) -eq 0 ]; then
        FSTR_RERUN="$FSTR_RERUN $arg"
    else
        FSTR_RERUN="$FSTR_RERUN \"$arg\""
    fi
    n=$((n + 1))
done
cd "$APP_ROOT"
if [ ! -f "$FSTR" ]; then
    fgen_fail l10n "Published and wired: $PUBLISHED_NAMES. Their screens reference localization keys that are missing: scripts/fstr.sh not found in this application." \
        "$FSTR_RERUN" echo "Add the keys by hand to both ARB files, then run gen-l10n."
fi
if ! fout_step l10n bash "$FSTR" ${L10N_ARGS[@]+"${L10N_ARGS[@]}"} "$APP_ROOT"; then
    fgen_fail l10n "Published and wired: $PUBLISHED_NAMES. Their localization keys are MISSING (the ARB files were restored)." \
        "$FSTR_RERUN" fout_extract_tail 15
fi

# --- 9. Phase 5: build_runner, ONE run, only for features with a model or DTO -------

if command -v dart &> /dev/null; then
    if [ "$HAS_MODELS" = true ]; then
        # fcodegen.sh --models is always a full build (never --build-filter) and
        # prints a bounded failure block with the log path.
        if ! fout_step models bash "$SCRIPT_DIR/fcodegen.sh" --models; then
            fgen_fail models "Published and wired: $PUBLISHED_NAMES. Their generated model code is incomplete." \
                "./scripts/fcodegen.sh --models" fout_extract_tail 25
        fi
    fi

    # --- 10. Phase 6: ONE format and ONE analysis over the new directories and the
    # wired files. Line wrapping depends on the feature-name length, so the
    # source templates cannot be formatter-exact for every name; this step makes
    # them compliant for any name. It never touches other user files (fverify's
    # format gate stays non-mutating by construction).
    if ! fout_step format dart format "${NEW_DIRS[@]}" ${WIRED_FILES[@]+"${WIRED_FILES[@]}"}; then
        fgen_fail format "Published and wired: $PUBLISHED_NAMES. dart format failed on the generated files or the files they were wired into." \
            "dart format ${NEW_DIRS[*]}" fout_extract_tail 25
    fi
    if ! fout_step analyze dart analyze --no-fatal-warnings "${NEW_DIRS[@]}" ${WIRED_FILES[@]+"${WIRED_FILES[@]}"}; then
        fgen_fail analyze "Published and wired: $PUBLISHED_NAMES, but the analyzer reports ERRORS in them or in the files they were wired into: the app does not compile. Errors in the new feature are usually a name clash: delete its lib/ and test/ directories and revert its lines in service_locator.dart, app_router.dart, route_constants.dart and test/core/di/service_locator_test.dart, then re-run with another name." \
            "" fout_extract_grep '^[[:space:]]*error ' 30
    fi
else
    echo -e "${RED}⚠️  Warning: 'dart' command not found. Run ./scripts/fcodegen.sh --models, dart format and dart analyze manually.${NC}" >&2
fi

echo "Next: fill in the placeholders (data source I/O, page texts), then ./scripts/fverify.sh --fix"
fout_ok "features=$FEATURE_COUNT files=$PUBLISHED_FILES"
