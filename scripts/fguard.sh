#!/usr/bin/env bash
# =============================================================================
# fguard.sh — commit guard: refuses a commit of app code that has not passed
# scripts/fverify.sh. It compares fingerprints, so it never runs tests itself.
#
# fverify.sh calls `install` and, after a green full run, `record`. The git
# pre-commit hook calls `check`. Passed fingerprints are kept in the shared git
# directory, so code verified in one worktree can be committed from another.
#
# The fingerprint covers the working tree (tracked + untracked, not ignored),
# not the index: verified work can be split into several commits. A file that
# is staged only in part draws a warning (its committed version was never
# verified as such). pubspec.yaml
# is left out on purpose (a version bump needs no new run); pubspec.lock
# carries the dependency changes. Markdown files are ignored.
#
# A second record lets fverify.sh skip a run whose exact content has already
# passed. Its fingerprint (`state`) leaves nothing out: every file that is not
# ignored, the ignored ones next to the code (generated Dart, local config),
# the resolved packages and the Flutter version. It is empty, so nothing is
# skipped, when something outside the repository could change unseen (a package
# used by path) or when a part cannot be read.
#
# Usage (from the app root):
#   scripts/fguard.sh fingerprint   # print the current fingerprint
#   scripts/fguard.sh record <fp>   # mark a fingerprint as verified
#   scripts/fguard.sh state         # print the complete fingerprint, or nothing
#   scripts/fguard.sh passed <fix|check> <state>      # mark it as passed now
#   scripts/fguard.sh was-passed <fix|check> <state>  # minutes since it passed;
#                                   # exit 1 when it has not in the last 12 hours
#   scripts/fguard.sh check         # pre-commit: exit 1 when not verified
#   scripts/fguard.sh install       # add the hook (never replaces another one)
#
# Opt out: `git commit --no-verify` once, or for the whole repository
# `git config flutterforge.commitguard false`.
# Bash 3.2 compatible.
# =============================================================================

set -euo pipefail

# -- Help (before anything else runs) --
case "${1:-}" in
  -h|--help)
    cat <<'USAGE'
Usage (from the app root; fverify.sh and the git hook run it for you):
  ./scripts/fguard.sh fingerprint   print the fingerprint of the app code
  ./scripts/fguard.sh record <fp>   mark a fingerprint as verified
  ./scripts/fguard.sh check         exit 1 when the code has not passed fverify.sh
  ./scripts/fguard.sh state         print the state of everything a run depends on
  ./scripts/fguard.sh passed <fix|check> <state>      note that fverify.sh passed
  ./scripts/fguard.sh was-passed <fix|check> <state>  exit 0 when it did, under 12 h ago
  ./scripts/fguard.sh install       add the pre-commit hook (never replaces one)

Opt out: `git commit --no-verify` once, or
`git config flutterforge.commitguard false` for the repository.
USAGE
    exit 0 ;;
esac

# Works on the current directory, which must be an app at the root of its
# repository (git runs the hook from there); anything else is a silent no-op.
[ -f pubspec.yaml ] || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0
[ -z "$(git rev-parse --show-prefix)" ] || exit 0
[ "$(git config --type=bool flutterforge.commitguard 2>/dev/null || true)" != "false" ] || exit 0

VERIFIED="$(git rev-parse --git-common-dir)/flutterforge-verified"
PASSED="$(git rev-parse --git-common-dir)/flutterforge-passed"
PASSED_FOR=43200 # seconds: tests may depend on the date or on outside services
MARKER="# flutterforge commit guard"
PATHS=(lib test integration_test test_driver bin tool l10n
  pubspec.lock analysis_options.yaml build.yaml l10n.yaml ':(exclude)*.md')

fingerprint() {
  git -c core.quotepath=off ls-files --cached --others --exclude-standard -- "${PATHS[@]}" \
    | env LC_ALL=C sort -u \
    | while IFS= read -r file; do
        if [ -f "$file" ]; then printf '%s\0' "$file"; fi
      done \
    | xargs -0 cksum /dev/null \
    | cksum | tr ' ' '-'
}

# Paths on stdin -> those that are files here.
existing() {
  while IFS= read -r file; do
    if [ -f "$file" ]; then printf '%s\n' "$file"; fi
  done
}

# Paths on stdin -> "<content hash> <path>"; fails when one cannot be read.
hashed() {
  local files hashes
  files="$(existing)"
  [ -n "$files" ] || return 0
  hashes="$(printf '%s\n' "$files" | git hash-object --stdin-paths 2>/dev/null)" || return 1
  paste -d' ' <(printf '%s\n' "$hashes") <(printf '%s\n' "$files")
}

# Reading every file again would take a minute in an app with gigabytes of store
# images, so unchanged tracked files use the hash git already has. Untracked files
# away from the code, or above 1 MB, count by size, times and inode: any write
# changes those.
state() {
  local packages=.dart_tool/package_config.json version tracked changed links near large far stat_format sum
  local -a dirs=()
  [ -f "$packages" ] && [ -f pubspec.lock ] || return 0
  # A package used by path outside the repository.
  if grep -Eq '^ +path: "?(\.\./|\.\."?$|/)' pubspec.lock; then return 0; fi
  # Files that git was told not to compare.
  [ -z "$(git ls-files -v | sed -n '/^[a-zS]/p')" ] || return 0
  version="$(flutter --version --machine 2>/dev/null)" || return 0
  [ -n "$version" ] || return 0
  tracked="$(git -c core.quotepath=off ls-files -s)" || return 0
  changed="$(git -c core.quotepath=off diff-files --name-only)" || return 0
  # A tracked link counts by the content of the file it points at.
  links="$(printf '%s\n' "$tracked" | sed -n 's/^120000 [^	]*	//p')"
  for dir in lib test integration_test test_driver bin tool l10n assets config packages; do
    if [ -d "$dir" ]; then dirs+=("$dir"); fi
  done
  # Untracked or ignored files next to the code, those at the root included.
  near="$({
    if [ "${#dirs[@]}" -gt 0 ]; then
      find "${dirs[@]}" \( -name build -o -name .dart_tool \) -prune -o \( -type f -o -type l \) -print
    fi
    for file in * .[!.]*; do
      if [ -f "$file" ]; then printf '%s\n' "$file"; fi
    done
    printf '%s\n' "$packages"
  } | grep -vE '^\.git$|(^|/)\.DS_Store$' | env LC_ALL=C sort -u | env LC_ALL=C comm -23 - <(git -c core.quotepath=off ls-files | env LC_ALL=C sort -u))" || return 0
  large="$({
    if [ "${#dirs[@]}" -gt 0 ]; then
      find "${dirs[@]}" \( -name build -o -name .dart_tool \) -prune -o -type f -size +2048 -print
    fi
  } | env LC_ALL=C sort | env LC_ALL=C comm -12 - <(printf '%s\n' "$near"))" || return 0
  near="$(env LC_ALL=C comm -23 <(printf '%s\n' "$near") <(printf '%s\n' "$large"))"
  far="$(git -c core.quotepath=off ls-files --others --exclude-standard | env LC_ALL=C sort -u \
    | env LC_ALL=C comm -23 - <(printf '%s\n' "$near"))" || return 0
  far="$(printf '%s\n' "$far" "$large" | env LC_ALL=C sort -u)"
  # A name that git or a list of lines cannot show as it is.
  [ -z "$(printf '%s\n' "$tracked" "$changed" "$far" | sed -n '/^"/p;/	"/p')" ] || return 0
  # A linked folder outside the repository could change unseen.
  [ -z "$(
    root="$(pwd -P)"
    printf '%s\n' "$links" "$near" | while IFS= read -r file; do
      [ -d "$root/$file" ] && [ -n "$file" ] || continue
      cd -P "$root/$file" || { echo out; continue; }
      case "$PWD/" in ("$root"/*) ;; (*) echo out ;; esac # bash 3.2 needs both parentheses
    done
  )" ] || return 0
  if stat -f %m . >/dev/null 2>&1; then stat_format=(-f '%N %z %Fm %Fc %i'); else stat_format=(-c '%n %s %y %z %i'); fi
  sum="$({
    printf '%s\n' "$version"
    {
      # "<mode> <hash> <stage><tab><path>" of the unchanged ones.
      { printf '%s\n' "$changed" "$links" | sed 's/^/-	/'; printf '%s\n' "$tracked"; } \
        | awk -F'\t' '$1 == "-" { other[$2] = 1; next } !($2 in other) { split($1, part, " "); print part[2], $2 }'
      printf '%s\n' "$changed" "$links" "$near" | env LC_ALL=C sort -u | hashed || echo unreadable
    } | env LC_ALL=C sort
    printf '%s\n' "$far" | existing | tr '\n' '\0' | xargs -0 stat "${stat_format[@]}"
  } | awk '$0 == "unreadable" { bad = 1 } { print } END { exit bad }' | git hash-object --stdin)" || return 0
  printf '%s\n' "$sum"
}

case "${1:-}" in
  fingerprint)
    fingerprint
    ;;
  state)
    state
    ;;
  passed)
    [ -n "${3:-}" ] || exit 0
    { tail -n 49 "$PASSED" 2>/dev/null || true; echo "$3 $2 $(date +%s)"; } > "$PASSED.$$"
    mv "$PASSED.$$" "$PASSED"
    ;;
  was-passed)
    [ -n "${3:-}" ] || exit 1
    # A run with --fix also proves the check; the reverse is not true.
    awk -v state="$3" -v mode="$2" -v now="$(date +%s)" -v limit="$PASSED_FOR" '
      $1 == state && ($2 == "fix" || $2 == mode) && $3 <= now && now - $3 < limit { at = $3 }
      END { if (at == "") exit 1; print int((now - at) / 60) }' "$PASSED" 2>/dev/null
    ;;
  record)
    [ -n "${2:-}" ] || exit 0
    # Keep the last 50 passed states.
    { tail -n 49 "$VERIFIED" 2>/dev/null || true; echo "$2"; } > "$VERIFIED.$$"
    mv "$VERIFIED.$$" "$VERIFIED"
    ;;
  check)
    if git diff --cached --quiet -- "${PATHS[@]}"; then exit 0; fi
    if grep -qxF "$(fingerprint)" "$VERIFIED" 2>/dev/null; then
      # The verified state is the working tree: a file staged only in part is
      # committed in a version fverify never saw. Warn, don't block (CI checks
      # the commit itself).
      PARTIAL="$(env LC_ALL=C comm -12 \
        <(git -c core.quotepath=off diff --name-only -- "${PATHS[@]}" | env LC_ALL=C sort) \
        <(git -c core.quotepath=off diff --cached --name-only -- "${PATHS[@]}" | env LC_ALL=C sort))"
      if [ -n "$PARTIAL" ]; then
        {
          echo "[guard] warning: these files are staged only in part, so the committed version differs from what fverify checked (CI checks the commit):"
          printf '%s\n' "$PARTIAL" | sed 's/^/[guard]   /'
        } >&2
      fi
      exit 0
    fi
    {
      echo "[guard] commit refused: this code has not passed ./scripts/fverify.sh since its last change."
      echo "[guard] Run './scripts/fverify.sh --fix', stage what it rewrote, then commit again."
      echo "[guard] Agents: use --no-verify only when the user asked for it."
    } >&2
    exit 1
    ;;
  install)
    HOOK="$(git rev-parse --git-path hooks)/pre-commit"
    if grep -qF "$MARKER" "$HOOK" 2>/dev/null; then exit 0; fi
    if [ -e "$HOOK" ] || [ -n "$(git config core.hooksPath || true)" ]; then
      echo "[guard] this repository manages its own git hooks; add 'bash scripts/fguard.sh check' to its pre-commit hook."
      exit 0
    fi
    mkdir -p "$(dirname "$HOOK")"
    cat > "$HOOK" <<HOOK_BODY
#!/bin/sh
$MARKER (installed by scripts/fverify.sh)
[ -f scripts/fguard.sh ] || exit 0
exec bash scripts/fguard.sh check
HOOK_BODY
    chmod +x "$HOOK"
    echo "[guard] pre-commit hook installed: commits of app code need a green fverify (opt out: git config flutterforge.commitguard false)."
    ;;
  *)
    echo "usage: scripts/fguard.sh fingerprint | record <fp> | state | passed <fix|check> <state> | was-passed <fix|check> <state> | check | install" >&2
    exit 2
    ;;
esac
