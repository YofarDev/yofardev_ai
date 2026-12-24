#!/usr/bin/env bash
# =============================================================================
# ftest.sh — `flutter test` through the machine-wide queue, made cheap.
#
# Use it instead of a bare `flutter test` (agents especially).
#
#   ./scripts/ftest.sh test/features/profile/   # while iterating: only the
#                                               # affected tests ("light" lane)
#   ./scripts/ftest.sh                          # full suite ("heavy" lane)
#   ./scripts/ftest.sh --slowest[=N] [paths]    # + the N slowest files/tests
#   ./scripts/ftest.sh --changed[=REF]          # only the tests the git diff
#                                               # (vs HEAD, or the merge-base of
#                                               # REF and HEAD) can affect
#   ./scripts/ftest.sh --reporter expanded test/core/
#
# What it does:
#   - waits for a slot in the queue shared by every project on this machine
#     (scripts/fqueue.sh): runs scoped to explicit paths use a separate light
#     lane, so a one-file check never waits behind another project's full
#     suite, and runs on a device have their own; tests run at lower CPU
#     priority;
#   - FULL runs compile per shard, not per file: test files are imported into
#     FORGE_TEST_SHARDS generated entrypoints (default = concurrency, 4;
#     .dart_tool/flutterforge/shard_<n>_test.dart, each file in a group named
#     after its path, files balanced by size) that run in parallel — per-file
#     loading was ~80% of a small app's full run, while large suites keep
#     their test bodies running in parallel. Files that need their own isolate
#     run separately: golden tests (paths are relative to the test file),
#     files with library-level @TestOn/@Tags/@Timeout/@Skip/@OnPlatform, files
#     with a `// ftest:isolate` line (state a shared isolate breaks, e.g. a
#     full app boot that needs fresh plugins), files whose main() returns a
#     Future (a shard cannot await it, so tests declared after an await would
#     come too late), and everything when a nested flutter_test_config.dart
#     exists.
#     FORGE_TEST_AGGREGATE=0 restores one isolate per file;
#   - runs of 4 test files or more (a folder, several files, --changed) are
#     grouped the same way, into 2 entrypoints of their own: a 17-file folder
#     takes 9 s instead of 19. Fewer files, a `?line=` path, or any option
#     besides --reporter/--concurrency keep one isolate per file;
#   - FULL runs skip test/architecture_test.dart when lib/, pubspec.lock and
#     the checker are unchanged since its last green run (stamp in
#     .dart_tool/flutterforge/). Only an unfiltered full run records that
#     stamp: any option besides --reporter/--concurrency (--name, --tags, ...)
#     may filter the gate out. It always runs on CI (CI=true) or with
#     FORGE_ARCH_ALWAYS=1;
#   - prints each compile error once (a broken file used to repeat it for
#     every test file importing it), without flutter_tools stack frames and
#     with project-relative paths;
#   - puts Rive's library back in build/ before the tests, in an app with
#     a `// ftest:rive` line in a file of test/;
#   - passing tests print nothing (`--reporter failures-only`) unless a
#     reporter is given;
#   - always ends with one verdict line, so `| tail` or a lost exit code never
#     hides the result: `FTEST ok tests=12 duration=8.1s`, or
#       ✗ test/features/a/a_flow_test.dart: shows the total
#           Expected: <3> · Actual: <2>
#       FTEST failed tests=1 duration=8.1s log=.dart_tool/flutterforge/logs/...
#     (at most 3 failures; the log holds everything the run printed, so read
#     it instead of running the tests again). No verdict with a JSON reporter.
#
# --slowest[=N] measures before optimizing (one isolate per file, so file
# load times are visible): it records the run with the JSON file reporter and
# prints the N slowest test files (load + run) and tests. Needs `uv`.
#
# --changed[=REF] maps the git diff against `git merge-base REF HEAD` (so
# commits added to REF after the branch point select nothing; default HEAD:
# staged + unstaged) plus untracked files to tests with scripts/fdeps.py (needs `uv`): a feature's
# tests and its consumers', never less than needed; core/, pubspec, ARB,
# helpers or anything unplaceable runs the FULL suite (one line says why).
# Only non-code changes: "nothing to test". A scoped run never stamps the
# architecture gate; finish with fverify.sh, which always runs everything.
#
# Environment: FORGE_QUEUE=0 (no queue), FORGE_QUEUE_SLOTS and the other queue
# settings (see scripts/fqueue.sh), FORGE_NICE (default 10),
# FORGE_TEST_CONCURRENCY (flutter test -j; default 4 full, 2 scoped),
# FORGE_TEST_AGGREGATE=0, FORGE_ARCH_ALWAYS=1.
# =============================================================================

set -euo pipefail

# -- Help (before anything else runs) --
for arg in "$@"; do
  case "$arg" in
    -h|--help)
      cat <<'USAGE'
Usage: ./scripts/ftest.sh [PATH...] [--changed[=REF]] [--slowest[=N]] [flutter test options]

  PATH...         only these test files or folders (use this while iterating)
  --changed       only the tests the git diff against HEAD can affect
  --changed=REF   the same against merge-base(REF, HEAD)
  --slowest[=N]   also list the N slowest files and tests (default 10)
  (no path)       the full suite

Four test files or more are grouped into a few entrypoints
(FORGE_TEST_AGGREGATE=0: one per file).
Waits for its turn in a machine-wide queue. Ends with up to 3 failures, then
`FTEST ok ...` or `FTEST failed ... log=<path>`: read that log for the rest.
Exit 0 ok, 1 failure, 2 usage. For the options of `flutter test` itself:
flutter test --help
USAGE
      exit 0 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=fqueue.sh
. "$SCRIPT_DIR/fqueue.sh"
# shellcheck source=fout.sh
. "$SCRIPT_DIR/fout.sh"

PROJECT_ROOT=""
dir="$PWD"
while [ "$dir" != "/" ]; do
  if [ -f "$dir/pubspec.yaml" ]; then
    PROJECT_ROOT="$dir"
    break
  fi
  dir="$(dirname "$dir")"
done
if [ -z "$PROJECT_ROOT" ]; then
  echo "Could not find pubspec.yaml." >&2
  exit 1
fi

FOUT_CALLER_DIR="$PWD"

# -- Arguments (Bash 3.2 + `set -u`: rebuild "$@", no arrays) -----------------
HAS_REPORTER=false
HAS_CONCURRENCY=false
HAS_PATHS=false
# Allowlist: any option not known to keep every test (reporter, concurrency)
# may filter the architecture test out, so its green run proves nothing.
STAMPABLE=true
SLOWEST=""
CHANGED=false
CHANGED_REF=""
VERDICT=true      # false when stdout is JSON for another tool
SCOPE=""          # the paths of a scoped run, one per line
MAY_GROUP=true    # false when a path is more than a plain test file or folder
TAKES_VALUE=false # the previous option may read this argument as its value
PREVIOUS=""
remaining=$#
while [ "$remaining" -gt 0 ]; do
  arg="$1"; shift
  after_option=$TAKES_VALUE
  TAKES_VALUE=false
  case "$arg" in
    --*=*|--slowest|--changed|--no-*|--pub|--coverage|--merge-coverage|--branch-coverage) ;;
    --update-goldens|--fail-fast|--run-skipped|--start-paused|--ignore-timeouts|--machine|--verbose|-v|--wasm) ;;
    --track-widget-creation|--test-assets|--enable-impeller|--experimental-faster-testing) ;;
    --*|-[a-zA-Z]) TAKES_VALUE=true ;;
  esac
  case "$PREVIOUS $arg" in
    *" --machine"|*" --reporter=json"|"-r json"|"--reporter json") VERDICT=false ;;
  esac
  PREVIOUS="$arg"
  case "$arg" in
    --slowest) SLOWEST=10 ;;
    --slowest=*) SLOWEST="${arg#--slowest=}" ;;
    --changed) CHANGED=true ;;
    --changed=*) CHANGED=true; CHANGED_REF="${arg#--changed=}" ;;
    -r|--reporter|--reporter=*) HAS_REPORTER=true; set -- "$@" "$arg" ;;
    -j|--concurrency|--concurrency=*|-j[0-9]*) HAS_CONCURRENCY=true; set -- "$@" "$arg" ;;
    -*) STAMPABLE=false; set -- "$@" "$arg" ;;
    *)
      # An existing path (relative to the current directory) scopes the run;
      # `file_test.dart?line=12` selects one test of it.
      if [ -e "${arg%%\?*}" ]; then
        HAS_PATHS=true
        case "$arg" in
          *[!A-Za-z0-9_./-]*|*..*) MAY_GROUP=false ;;
          test/*_test.dart) ;;
          test|test/*) [ -d "$arg" ] || MAY_GROUP=false ;;
          *) MAY_GROUP=false ;;
        esac
        SCOPE="$SCOPE$arg
"
      elif [ "$after_option" = false ]; then
        # Dropped silently, it would turn a scoped run into the full suite.
        echo "No such test file or folder: $arg" >&2
        exit 2
      fi
      set -- "$@" "$arg"
      ;;
  esac
  remaining=$((remaining - 1))
done
case "$SLOWEST" in
  '') ;;
  *[!0-9]*|0) echo "--slowest takes a positive number (e.g. --slowest=20)." >&2; exit 2 ;;
esac
# -- --changed: map the git diff to test paths (or the full suite) -----------------
if [ "$CHANGED" = true ]; then
  if ! command -v uv >/dev/null 2>&1; then
    echo "[ftest] --changed: uv not found → full suite"
  else
    cd "$PROJECT_ROOT"
    CHANGED_STATUS=0
    if [ -n "$CHANGED_REF" ]; then
      CHANGED_OUT="$(uv run --no-project "$SCRIPT_DIR/fdeps.py" tests-for --ref "$CHANGED_REF")" || CHANGED_STATUS=$?
    else
      CHANGED_OUT="$(uv run --no-project "$SCRIPT_DIR/fdeps.py" tests-for)" || CHANGED_STATUS=$?
    fi
    if [ "$CHANGED_STATUS" -eq 2 ]; then
      echo "[ftest] --changed: could not use ref '$CHANGED_REF'." >&2
      exit 2
    elif [ "$CHANGED_STATUS" -ne 0 ]; then
      echo "[ftest] --changed: fdeps failed → full suite"
    else
      CHANGED_KIND="$(printf '%s\n' "$CHANGED_OUT" | head -n 1)"
      CHANGED_SUMMARY="$(printf '%s\n' "$CHANGED_OUT" | sed -n 's/^SUMMARY //p')"
      echo "[ftest] --changed: $CHANGED_SUMMARY"
      case "$CHANGED_KIND" in
        NONE)
          FOUT_SCOPE=paths
          fout_init FTEST "$PROJECT_ROOT"
          fout_ok "tests=0"
          exit 0
          ;;
        PATHS)
          while IFS= read -r changed_path; do
            [ -z "$changed_path" ] && continue
            set -- "$@" "$changed_path"
            SCOPE="$SCOPE$changed_path
"
            HAS_PATHS=true
          done <<EOF_CHANGED
$(printf '%s\n' "$CHANGED_OUT" | sed '1d;/^SUMMARY /d')
EOF_CHANGED
          ;;
      esac
    fi
  fi
fi
LANE=heavy
FOUT_SCOPE=full
[ "$STAMPABLE" = true ] || FOUT_SCOPE=options # they may leave tests out
if [ "$HAS_PATHS" = true ]; then
  FOUT_SCOPE=paths
  LANE=light
  if fqueue_is_device_run "$@"; then
    LANE=device
  fi
fi
[ "$HAS_REPORTER" = true ] || set -- --reporter failures-only "$@"
if [ "$HAS_CONCURRENCY" = false ]; then
  if [ -n "${FORGE_TEST_CONCURRENCY:-}" ]; then
    set -- "--concurrency=$FORGE_TEST_CONCURRENCY" "$@"
  elif [ "$LANE" != heavy ]; then
    set -- --concurrency=2 "$@"
  else
    # Measured: -j8 was no faster than -j5 (compiles are serialized) and -j4
    # cut peak memory by a third.
    set -- --concurrency=4 "$@"
  fi
fi

# -- Output filter: each compile error once, no tool frames, short paths -------
filter_output() {
  awk -v root="$PROJECT_ROOT/" -v phys="$(cd "$PROJECT_ROOT" && pwd -P)/" '
    function strip(line, prefix,    i) {
      while ((i = index(line, prefix)) > 0) {
        line = substr(line, 1, i - 1) substr(line, i + length(prefix))
      }
      return line
    }
    function shorten(line) {
      line = strip(line, "file://")
      line = strip(line, phys)
      return strip(line, root)
    }
    /package:flutter_tools\// || /dart:async\// || /dart:async-patch\// || /dart:isolate-patch\// { next }
    # A repeated compile error: drop its notes and source excerpt up to the
    # caret marker (bounded, so an unusual block can never hide real output).
    skipping > 0 && !/ Error: / {
      skipping--
      if ($0 ~ /^[ \t]*\^+[ \t]*$/) skipping = 0
      next
    }
    { skipping = 0 }
    / Error: / {
      # Same error raw and inside a "Failed to load" block: one key.
      key = shorten($0)
      sub(/^[ \t]+/, "", key)
      sub(/^Compilation failed for testPath=[^:]*: /, "", key)
      if (key in seen) { repeats++; skipping = 8; next }
      seen[key] = 1
    }
    { print shorten($0); fflush() }
    END {
      if (repeats > 0) printf("(%d repeated compile error(s) omitted)\n", repeats)
    }
  '
}

# An app whose tests load Rive says so with a `// ftest:rive` line in a file of
# test/. rive_native looks for its library in the app's build/ folder, which
# fclean.sh deletes and a new worktree lacks: put it back from the package's own
# copy in the pub cache. Never a download, and never without that line: other
# apps test their fallback, with no Rive at all.
tests_load_rive() {
  grep -rq --include='*.dart' '^// ftest:rive' "$PROJECT_ROOT/test" 2>/dev/null
}

restore_rive_library() {
  local config="$PROJECT_ROOT/.dart_tool/package_config.json" package source target
  tests_load_rive || return 0
  [ "$(uname -s)" = Darwin ] || return 0
  # A new worktree: the package's folder is known only after `pub get`.
  if [ ! -f "$config" ]; then
    (cd "$PROJECT_ROOT" && fqueue_nice flutter pub get) > /dev/null 2>&1 || true
  fi
  package="$(awk -F'"' '
    $2 == "name" { found = ($4 == "rive_native") }
    found && $2 == "rootUri" { print $4; exit }
  ' "$config" 2>/dev/null | sed -e 's#^file://##' -e 's#%20# #g' || true)"
  case "$package" in
    ""|/*) ;;
    *) package="$PROJECT_ROOT/.dart_tool/$package" ;;
  esac
  source="$package/native/build/macosx/bin/debug_shared/librive_native.dylib"
  target="$PROJECT_ROOT/build/rive_native/native/build/macosx/bin/debug_shared/librive_native.dylib"
  if [ -z "$package" ] || [ ! -f "$source" ]; then
    [ -f "$target" ] || echo "[ftest] Rive's library is not on this machine: \`dart run rive_native:setup -p macos\` downloads it." >&2
    return 0
  fi
  # Another version after a package upgrade is replaced too.
  cmp -s "$source" "$target" && return 0
  # Written aside, then renamed: another run may be loading it. `-c` shares the
  # disk blocks (56 MB) where the disk can.
  if mkdir -p "${target%/*}" 2>/dev/null \
    && { cp -c "$source" "$target.$$" 2>/dev/null || cp "$source" "$target.$$"; } \
    && mv -f "$target.$$" "$target"; then
    echo "[ftest] Rive's library restored in build/." >&2
  else
    rm -f "$target.$$" 2>/dev/null || true
    echo "[ftest] could not restore Rive's library in build/." >&2
  fi
  return 0
}

# Runs flutter test through the queue and the filter, printing the output and
# keeping it in the run's log; returns flutter's status.
run_flutter_test() {
  local status=0
  set +e
  fqueue_nice flutter test "$@" 2>&1 | filter_output | tee "$FOUT_LOG"
  status=${PIPESTATUS[0]}
  set -e
  return "$status"
}

# Reads a finished run's log. First line: the counts (`tests=3`, or
# `tests=12 skipped=1` when nothing failed; empty when the run printed none).
# Then at most 3 failures, two lines each: `✗ file: test`, and its reason.
# Works on the failures-only, expanded and compact reporters. In the C locale:
# in a UTF-8 one, macOS awk aborts on a character cut in two. Always through
# `env`: a bare `LC_ALL=C cmd` in a subshell makes Homebrew's bash change its own
# locale after a fork, which crashes it now and then on macOS (exit 139).
summarize_run() {
  env LC_ALL=C awk -v limit=3 '
    function clip(text, max,    cut) {
      if (length(text) <= max) return text
      cut = substr(text, 1, max)
      # At a space, else without the last multi-byte character: it may be cut.
      if (match(cut, /^.* /) && RLENGTH > max / 2) cut = substr(cut, 1, RLENGTH - 1)
      else sub(/[\300-\377][\200-\277]*$/, "", cut)
      return cut "…"
    }
    function trim(text) { gsub(/^[ \t]+|[ \t]+$/, "", text); return text }
    # One more line of a failure message. A long "Actual:" goes on over deeply
    # indented lines; dropping them keeps the "Which:" that follows in sight.
    # A plain list or map ("Actual: [") keeps its first element.
    function add(text, more) {
      if (more ~ /^         / && text != "") {
        return text ~ /Actual: [^ ]*[[{]$/ ? text " " clip(trim(more), 160) " …" : text
      }
      more = trim(more)
      if (more ~ /^(Expected|Actual):/) more = clip(more, 110)
      return text == "" ? more : text " · " more
    }
    # "path: name" -> "path: name" of the real test file (aggregated runs put
    # the file name in a group of a generated entrypoint).
    function title(key) {
      sub(/^\.dart_tool\/flutterforge\/shard_[0-9]+_test\.dart: /, "", key)
      if (match(key, /^test\/[^ :]*_test\.dart /)) {
        key = substr(key, 1, RLENGTH - 1) ": " substr(key, RLENGTH + 1)
      }
      return key
    }
    function finish_failure() {
      if (current == "") return
      if (reason[current] == "") reason[current] = direct
      current = ""; direct = ""
    }
    # The compact reporter overwrites its line: only the last one counts.
    /\r/ { sub(/\r+$/, ""); sub(/^.*\r/, ""); sub(/ +$/, "") }
    # A progress line: "+3 ~1 -2: name", with a time in the other reporters.
    /^([0-9]+:[0-9][0-9] )?\+[0-9]+( ~[0-9]+)?( -[0-9]+)?: / {
      finish_failure()
      in_block = 0
      match($0, /\+[0-9]+( ~[0-9]+)?( -[0-9]+)?: /)
      counts = substr($0, RSTART, RLENGTH - 2)
      key = substr($0, RSTART + RLENGTH)
      if (!match(key, / \[E\]( \(attempt [0-9]+ of [0-9]+\))?$/)) { running = key; next }
      attempt = substr(key, RSTART, RLENGTH)
      key = substr(key, 1, RSTART - 1)
      # A test that is tried again has not failed yet.
      if (split(attempt, part, /[^0-9]+/) > 2 && part[2] < part[3]) { running = key; next }
      incomplete = sub(/ - did not complete$/, "", key)
      unfinished += incomplete
      if (key ~ /^loading [^ ]*_test\.dart$/) {
        # One broken library fails every file importing it: one entry. Its
        # errors come before the first of them, and are not printed again.
        sub(/^loading /, "", key)
        if (new_error == "" && causes == 1) new_error = only_cause
        if (new_error == "" && causes > 1) new_error = "a compile error printed before: see the log"
        loading = new_error == "" ? key : new_error
        if (!(loading in load_count)) { order[++failures] = "load " loading; load_file[loading] = key }
        load_count[loading]++
        current = "load " loading
        reason[current] = new_error
        new_error = ""
        next
      }
      if (!(key in failed)) { failed[key] = 1; order[++failures] = key }
      if (incomplete && reason[key] == "") reason[key] = "did not complete"
      current = key
      next
    }
    # A compile error; those printed together have one cause. Indented, it is
    # part of the "Failed to load" message of the file just named.
    /^ *[^ ]+\.dart:[0-9]+:[0-9]+: Error: / {
      if (current ~ /^load / && /^ /) { if (reason[current] == "") reason[current] = trim($0) }
      else if (new_error == "") { new_error = only_cause = trim($0); causes++ }
      next
    }
    # Where it failed: the first line of its own test file in the stack trace.
    /_test\.dart(:| |  *line )[0-9]/ && !/flutterforge\/shard_/ {
      key = current != "" ? current : running
      if (!(key in line_of) && match($0, /[^ (]*_test\.dart(:| |  *line )[0-9]+/)) {
        line = substr($0, RSTART, RLENGTH)
        file = line
        sub(/_test\.dart.*$/, "_test.dart", file)
        sub(/^.*[^0-9]/, "", line)
        if (title(key) !~ /^[^ :]*_test\.dart: / || index(title(key), file ": ") == 1) {
          file_of[key] = file
          line_of[key] = line
        }
      }
    }
    # flutter_test prints the exception before the "[E]" line of its test.
    /^══╡ EXCEPTION CAUGHT BY / { in_block = 1; message = ""; next }
    # "The following X was thrown building Foo(dirty,": may wrap up to its colon.
    in_block == 1 && /^The following / { in_block = 2 }
    in_block == 2 { if (/:$/) in_block = 3; next }
    in_block == 3 {
      if ($0 ~ /^[ \t]*$/ || $0 ~ /^#[0-9]/) {
        if (message == "") next
        if (reason[running] == "") reason[running] = message
        in_block = 0
      } else {
        message = add(message, $0)
      }
      next
    }
    # Plain test() failures: the message follows the "[E]" line, indented, up
    # to its stack trace.
    current != "" && /^  / && !stack[current] {
      line = trim($0)
      if (line ~ /^(package:|dart:|#[0-9])/ || line ~ /^[^ ]+\.dart [0-9]+:[0-9]+ /) { stack[current] = 1; next }
      if (line == "" || line == "." || line ~ /^Test failed\. See exception logs above/ \
        || line ~ /^The test description was:/ || line ~ /^Failed to load /) next
      if (length(direct) < 400) direct = add(direct, substr($0, 3))
    }
    END {
      finish_failure()
      passed = skipped = bad = 0
      if (match(counts, /\+[0-9]+/)) passed = substr(counts, RSTART + 1, RLENGTH - 1)
      if (match(counts, /~[0-9]+/)) skipped = substr(counts, RSTART + 1, RLENGTH - 1)
      if (match(counts, /-[0-9]+/)) bad = substr(counts, RSTART + 1, RLENGTH - 1)
      # Tests still running when the run ended are not in the count.
      bad += unfinished
      if (bad < failures) bad = failures
      if (counts == "") print ""
      else if (bad > 0) print "tests=" bad (failures > limit ? " shown=" limit : "")
      else print "tests=" passed (skipped > 0 ? " skipped=" skipped : "")
      for (i = 1; i <= failures && i <= limit; i++) {
        key = order[i]
        if (key ~ /^load /) {
          loading = substr(key, 6)
          name = load_file[loading]
          if (name ~ /^\.dart_tool\//) name = "test files"
          else if (load_count[loading] > 1) name = name " and " (load_count[loading] - 1) " more"
          name = name ": failed to load"
        } else {
          name = title(key)
          # A run of one file prints its tests without the file name.
          file = key in file_of ? file_of[key] : only
          if (file != "" && name !~ /_test\.dart: /) name = file ": " name
        }
        print "✗ " clip(name, 160) (key in line_of && key !~ /^load / ? " (line " line_of[key] ")" : "")
        print "    " (reason[key] == "" ? "no reason printed: see the log" : clip(reason[key], 240))
      }
    }
  ' "only=$ONLY_FILE" "$FOUT_LOG"
}

# Ends the run: failures and the verdict last, whatever the reporter printed.
finish() {
  local status="$1" summary counts
  if [ "$VERDICT" = false ]; then
    exit "$status"
  fi
  summary="$(summarize_run || true)"
  counts="$(printf '%s\n' "$summary" | sed -n '1p')"
  if [ "$status" -eq 0 ]; then
    fout_ok "${counts:-tests=0}"
    exit 0
  fi
  case "$summary" in
    *"✗ "*) printf '%s\n' "$summary" | sed '1d' ;;
    # Nothing failed by name (no test matched, a crash): flutter's last lines,
    # just above, say why.
    *) counts="exit=$status" ;;
  esac
  if grep -q "symbol 'makeFlutterFactory'" "$FOUT_LOG" && ! tests_load_rive; then
    echo "Rive's library was not loaded. If these tests need it, add a \`// ftest:rive\` line to one of them: ftest.sh then restores it (never run its setup with --clean: that erases the copy every app shares)."
  fi
  # Inside fverify.sh its own verdict, printed next, names the log.
  if [ "${FORGE_FTEST_NESTED:-0}" = "1" ]; then
    fout_verdict failed "$counts"
  else
    fout_verdict failed "$counts" "log=$(fout_log_path)"
  fi
  exit "$status"
}

# The file of a run of one file (the reporter then leaves it out of the names).
ONLY_FILE=""
if [ "$LANE" != heavy ]; then
  for arg in "$@"; do
    case "$arg" in
      *_test.dart|*_test.dart\?*)
        if [ -n "$ONLY_FILE" ]; then ONLY_FILE=""; break; fi
        ONLY_FILE="${arg%%\?*}"
        ;;
    esac
  done
fi

fqueue_acquire "ftest" "$LANE"
fout_init FTEST "$PROJECT_ROOT"
# As fqueue.sh sets them, plus the verdict. Not inside fverify.sh, which stops
# this script itself.
if [ "${FORGE_FTEST_NESTED:-0}" != "1" ]; then
  trap 'fqueue_release; fout_verdict failed interrupted "log=$(fout_log_path)"; exit 130' INT
  trap 'fqueue_release; fout_verdict failed interrupted "log=$(fout_log_path)"; exit 143' TERM
fi

restore_rive_library

# -- --slowest: one isolate per file, timings summarized ------------------------
if [ -n "$SLOWEST" ]; then
  TIMINGS="$(mktemp "${TMPDIR:-/tmp}/ftest-timings.XXXXXX")"
  trap 'rm -f "$TIMINGS"; fqueue_release' EXIT
  STATUS=0
  run_flutter_test --file-reporter "json:$TIMINGS" "$@" || STATUS=$?
  echo ""
  echo "-- slowest (top $SLOWEST) ------------------------------------------------"
  uv run --no-project python - "$TIMINGS" "$SLOWEST" <<'PYEOF' || echo "(timing summary unavailable: needs uv)"
import json, os, sys

path, limit = sys.argv[1], int(sys.argv[2])
suites, tests, starts, done = {}, {}, {}, {}
with open(path, encoding="utf-8") as handle:
    for line in handle:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        kind = event.get("type")
        if kind == "suite":
            raw = event["suite"].get("path") or "?"
            suites[event["suite"]["id"]] = os.path.relpath(raw) if os.path.isabs(raw) else raw
        elif kind == "testStart":
            test = event["test"]
            tests[test["id"]] = (test.get("suiteID"), test.get("name", ""))
            starts[test["id"]] = event["time"]
        elif kind == "testDone" and event["testID"] in starts:
            done[event["testID"]] = event["time"]

per_file, per_test = {}, []
for test_id, end in done.items():
    suite_id, name = tests[test_id]
    elapsed = end - starts[test_id]
    file = suites.get(suite_id, "?")
    first, last = per_file.get(file, (starts[test_id], end))
    per_file[file] = (min(first, starts[test_id]), max(last, end))
    if not name.startswith("loading "):
        per_test.append((elapsed, file, name))

print("files (load + run):")
for file, (first, last) in sorted(per_file.items(), key=lambda kv: kv[1][0] - kv[1][1])[:limit]:
    print(f"  {(last - first) / 1000:7.2f}s  {file}")
print("tests:")
for elapsed, file, name in sorted(per_test, reverse=True)[:limit]:
    print(f"  {elapsed / 1000:7.2f}s  {file}: {name}")
PYEOF
  finish "$STATUS"
fi

# -- Scoped runs of several files: grouped like a full run ----------------------
SCOPE_FILES=""
if [ "$LANE" = light ] && [ "$MAY_GROUP" = true ] && [ "$STAMPABLE" = true ] && [ "$PWD" = "$PROJECT_ROOT" ] \
  && [ "${FORGE_TEST_AGGREGATE:-1}" != "0" ]; then
  SCOPE_FILES="$(printf '%s' "$SCOPE" | while IFS= read -r path; do
    find "$path" -name '*_test.dart' -type f
  done | sed 's|//*|/|g' | env LC_ALL=C sort -u)"
  # A name the generated Dart or the word splitting below could break on.
  if [ -n "$(printf '%s\n' "$SCOPE_FILES" | sed -n '/[^A-Za-z0-9_.\/-]/p')" ]; then SCOPE_FILES=""; fi
  if [ "$(printf '%s\n' "$SCOPE_FILES" | wc -l)" -lt 4 ]; then SCOPE_FILES=""; fi
fi
if [ -n "$SCOPE_FILES" ]; then
  # Without the paths: the entrypoints replace them.
  remaining=$#
  while [ "$remaining" -gt 0 ]; do
    arg="$1"; shift
    case "
$SCOPE" in
      *"
$arg
"*) ;;
      *) set -- "$@" "$arg" ;;
    esac
    remaining=$((remaining - 1))
  done
fi

# -- Other scoped runs, or aggregation disabled: plain flutter test ------------
if { [ "$LANE" != heavy ] && [ -z "$SCOPE_FILES" ]; } || [ "${FORGE_TEST_AGGREGATE:-1}" = "0" ] || [ ! -d "$PROJECT_ROOT/test" ]; then
  STATUS=0
  run_flutter_test "$@" || STATUS=$?
  finish "$STATUS"
fi

# -- Full run: one aggregated entrypoint + files that need their own isolate ---
cd "$PROJECT_ROOT"
STATE_DIR=".dart_tool/flutterforge"
mkdir -p "$STATE_DIR"
ARCH_TEST="test/architecture_test.dart"
ARCH_STAMP="$STATE_DIR/architecture.stamp"

ALL_FILES="$SCOPE_FILES"
[ -n "$ALL_FILES" ] || ALL_FILES="$(find test -name '*_test.dart' -type f | env LC_ALL=C sort)"
if [ -z "$ALL_FILES" ]; then
  # No test files: let flutter test report that in its own words.
  STATUS=0
  run_flutter_test "$@" || STATUS=$?
  finish "$STATUS"
fi
NESTED_CONFIG="$(find test -mindepth 2 -name 'flutter_test_config.dart' | head -n 1)"

# Golden comparisons resolve paths relative to the test file, so golden tests
# keep their own isolate — also when they go through a shared helper
# (test/**/golden_harness.dart calling matchesGoldenFile).
GOLDEN_HELPERS="$(grep -rl 'matchesGoldenFile' test --include='*.dart' 2>/dev/null \
  | grep -v '_test\.dart$' | sed 's|.*/||' | env LC_ALL=C sort -u || true)"
uses_golden_helper() {
  local helper
  for helper in $GOLDEN_HELPERS; do
    if grep -Eq "^import ['\"][^'\"]*/?$helper['\"]" "$1"; then
      return 0
    fi
  done
  return 1
}

# A main() declared as returning a Future, or marked async, possibly over
# several lines (newlines joined first). A false positive only costs one
# extra isolate.
returns_future_main() {
  tr '\n' ' ' < "$1" | grep -Eq \
    '(^|[^A-Za-z0-9_])Future[[:space:]]*(<[^>]*>)?[[:space:]]+main[[:space:]]*\(|(^|[^A-Za-z0-9_.])main[[:space:]]*\([^)]*\)[[:space:]]*async'
}

AGGREGATED=""
STANDALONE=""
for file in $ALL_FILES; do
  if [ "$file" = "$ARCH_TEST" ]; then
    if [ -n "$SCOPE_FILES" ]; then STANDALONE="$STANDALONE $file"; fi
    continue
  fi
  if [ -n "$NESTED_CONFIG" ] \
    || grep -q 'matchesGoldenFile' "$file" \
    || uses_golden_helper "$file" \
    || grep -q '^// ftest:isolate' "$file" \
    || returns_future_main "$file" \
    || grep -Eq '^@(TestOn|Tags|Timeout|Skip|OnPlatform)' "$file" \
    || ! grep -Eq '(^|[^A-Za-z0-9_])main *\( *\)' "$file"; then
    STANDALONE="$STANDALONE $file"
  else
    AGGREGATED="$AGGREGATED $file"
  fi
done

# "v2": stamps from before the filtered-run fix may be wrong; the format
# change makes the first run after the upgrade run the gate.
arch_fingerprint() {
  printf 'v2 '
  {
    find lib -type f -name '*.dart' | env LC_ALL=C sort | while IFS= read -r source; do
      cksum "$source"
    done
    for extra in pubspec.lock "$ARCH_TEST" test/support/architecture_checker.dart; do
      if [ -f "$extra" ]; then
        cksum "$extra"
      fi
    done
  } | cksum
}

RUN_ARCH=false
FINGERPRINT=""
if [ -z "$SCOPE_FILES" ] && [ -f "$ARCH_TEST" ]; then
  FINGERPRINT="$(arch_fingerprint)"
  if [ "${CI:-}" = "true" ] || [ "${FORGE_ARCH_ALWAYS:-0}" = "1" ] \
    || [ "$(cat "$ARCH_STAMP" 2>/dev/null || true)" != "$FINGERPRINT" ]; then
    RUN_ARCH=true
  else
    echo "[ftest] architecture gate: lib/ unchanged since its last green run — skipped (FORGE_ARCH_ALWAYS=1 forces it)."
  fi
fi

# Writes one aggregated entrypoint: $1 = output path, remaining = test files.
write_shard() {
  local entry="$1" index=0 file
  shift
  {
    echo "// GENERATED by scripts/ftest.sh for full runs — do not edit or commit."
    echo "// These test files run in one isolate (compiled once)."
    echo "// ignore_for_file: type=lint"
    echo "import 'package:flutter_test/flutter_test.dart';"
    if [ -f test/flutter_test_config.dart ]; then
      echo "import '../../test/flutter_test_config.dart' as forge_config;"
    fi
    for file in "$@"; do
      echo "import '../../$file' as t$index;"
      index=$((index + 1))
    done
    echo ""
    if [ -f test/flutter_test_config.dart ]; then
      echo "Future<void> main() => forge_config.testExecutable(_all);"
      echo ""
      echo "void _all() {"
    else
      echo "void main() {"
    fi
    index=0
    for file in "$@"; do
      echo "  group('$file', () {"
      echo "    _load(t$index.main);"
      echo "  });"
      index=$((index + 1))
    done
    echo "}"
    echo ""
    echo "// A file whose main() throws fails alone (as in its own isolate), not the run."
    echo "void _load(Function main) {"
    echo "  try {"
    echo "    main();"
    echo "  } catch (error, stackTrace) {"
    echo "    test('loading', () => Error.throwWithStackTrace(error, stackTrace));"
    echo "  }"
    echo "}"
  } > "$entry"
}

# Shards: one compile each, run in parallel (test bodies keep their
# parallelism; compiles drop from one per file to one per shard). Files are
# balanced by size, largest first, onto the lightest shard.
SHARDS="${FORGE_TEST_SHARDS:-${FORGE_TEST_CONCURRENCY:-4}}"
SHARD_PREFIX="$STATE_DIR/shard_"
if [ -n "$SCOPE_FILES" ]; then
  # Its own files: a full run of this folder may be using the others.
  SHARDS=2
  SHARD_PREFIX="$STATE_DIR/shard_0$$"
  trap 'rm -f "${SHARD_PREFIX}0_test.dart" "${SHARD_PREFIX}1_test.dart"; fqueue_release' EXIT
  find "$STATE_DIR" -maxdepth 1 -name 'shard_0?*_test.dart' -mtime +1 -exec rm -f {} + # of killed runs
fi
case "$SHARDS" in ''|*[!0-9]*|0) SHARDS=4 ;; esac
TARGETS=""
if [ -n "$AGGREGATED" ]; then
  ASSIGNMENT="$(for file in $AGGREGATED; do printf '%s %s\n' "$(wc -c < "$file" | tr -d ' ')" "$file"; done \
    | env LC_ALL=C sort -k1,1nr -k2,2 \
    | awk -v n="$SHARDS" '{
        best = 0
        for (i = 1; i < n; i++) if (load[i] < load[best]) best = i
        load[best] += $1
        print best, $2
      }')"
  shard=0
  while [ "$shard" -lt "$SHARDS" ]; do
    SHARD_FILES="$(printf '%s\n' "$ASSIGNMENT" | awk -v s="$shard" '$1 == s { print $2 }' | env LC_ALL=C sort)"
    if [ -n "$SHARD_FILES" ]; then
      # shellcheck disable=SC2086 # plain test paths
      write_shard "${SHARD_PREFIX}${shard}_test.dart" $SHARD_FILES
      TARGETS="$TARGETS ${SHARD_PREFIX}${shard}_test.dart"
    fi
    shard=$((shard + 1))
  done
fi
TARGETS="$TARGETS $STANDALONE"
if [ "$RUN_ARCH" = true ]; then
  TARGETS="$TARGETS $ARCH_TEST"
fi

if [ -z "${TARGETS// /}" ]; then
  echo "[ftest] nothing to run."
  fout_ok "tests=0"
  exit 0
fi

STATUS=0
# shellcheck disable=SC2086 # TARGETS holds plain test paths (no spaces)
run_flutter_test "$@" $TARGETS || STATUS=$?
if [ "$STATUS" -eq 0 ] && [ "$RUN_ARCH" = true ] && [ "$STAMPABLE" = true ]; then
  printf '%s\n' "$FINGERPRINT" > "$ARCH_STAMP"
fi
finish "$STATUS"
