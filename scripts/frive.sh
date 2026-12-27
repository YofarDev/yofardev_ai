#!/usr/bin/env bash
# Rebuild the UI kit: rive/ui_kit -> assets/rive/ui/ui_kit.riv, from rive/tools/gen_ui_kit.py.
#   ./scripts/frive.sh
# The stage (assets/rive/stage.riv: the places and the avatar) has its own build: rive/ghibli/build.sh.
# Requires: rive CLI (1.8.x — the 1.9+ CLI watermarks local builds; installed via
# releases.rive.app/cli/install.sh with RIVE_VERSION=1.8.0 into ~/.rive/bin) and uv on PATH.
# Deterministic: the generator uses fixed ids.
# Fails on any build warning, a size over budget (150 KB; posters 40 KB each), or any name that differs
# from rive/CONTRACT.md (rive/tools/check_contract.py).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="$ROOT/rive/tools"
KIT="$ROOT/rive/ui_kit"
DEST="$ROOT/assets/rive/ui/ui_kit.riv"

if [ $# -gt 0 ]; then
  echo "✗ frive.sh takes no argument (the stage: rive/ghibli/build.sh)"; exit 64
fi

VERSION="$(rive --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -1 || true)"
if [ "$VERSION" != "1.8" ]; then
  echo "✗ needs the rive CLI 1.8.x on PATH, found ${VERSION:-none} (see the header of this script)"; exit 1
fi

echo "▸ generating RML"
uv run "$TOOLS/gen_ui_kit.py" >/dev/null

echo "▸ building"
LOG="$KIT/build/frive.log"
mkdir -p "$KIT/build" "$(dirname "$DEST")"
rive "$KIT" --once >/dev/null 2>"$LOG" || { cat "$LOG"; echo "✗ build failed: ui_kit"; exit 1; }
if grep -qE "[1-9][0-9]* (errors|warnings)" "$LOG"; then
  cat "$LOG"; echo "✗ ui_kit built with errors/warnings"; exit 1
fi
cp "$KIT/build/ui_kit.riv" "$DEST"
echo "✓ ui_kit.riv  $(wc -c <"$DEST" | tr -d ' ') B"

echo "▸ contract self-check"
uv run "$TOOLS/check_contract.py"
echo "✓ done"
