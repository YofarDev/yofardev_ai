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
# Usage (from the app root):
#   scripts/fguard.sh fingerprint   # print the current fingerprint
#   scripts/fguard.sh record <fp>   # mark a fingerprint as verified
#   scripts/fguard.sh check         # pre-commit: exit 1 when not verified
#   scripts/fguard.sh install       # add the hook (never replaces another one)
#
# Opt out: `git commit --no-verify` once, or for the whole repository
# `git config flutterforge.commitguard false`.
# Bash 3.2 compatible.
# =============================================================================

set -euo pipefail

# Works on the current directory, which must be an app at the root of its
# repository (git runs the hook from there); anything else is a silent no-op.
[ -f pubspec.yaml ] || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0
[ -z "$(git rev-parse --show-prefix)" ] || exit 0
[ "$(git config --type=bool flutterforge.commitguard 2>/dev/null || true)" != "false" ] || exit 0

VERIFIED="$(git rev-parse --git-common-dir)/flutterforge-verified"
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

case "${1:-}" in
  fingerprint)
    fingerprint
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
    echo "usage: scripts/fguard.sh fingerprint | record <fp> | check | install" >&2
    exit 2
    ;;
esac
