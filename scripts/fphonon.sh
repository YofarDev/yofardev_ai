#!/usr/bin/env bash
# Copies the Phonon voice assets into the asset folders the app bundles.
# The weights are not in git (gated on Hugging Face, ~190 MB): run this once
# per checkout, before `flutter build` / `flutter run`.
#
#   assets/phonon/          Android: q8 checkpoint + voices/Trevor, Marius
#   assets/phonon_coreml/   iOS/macOS: the exported Core ML bundle, its voices
#                           made from the checkpoint's by phonon_coreml_voice.py
#
# Env: PHONON_MODELS, the folder that holds phonon-40m-multilingual/,
#      coreml-40m-multilingual/, voices-intl-male/ and voices-fr/
#      (default /Volumes/ExternalDiskYo/Agents/models/phonon).
# Usage: scripts/fphonon.sh
#        scripts/fphonon.sh --check
set -euo pipefail
cd "$(dirname "$0")/.."
SRC="${PHONON_MODELS:-/Volumes/ExternalDiskYo/Agents/models/phonon}"
CKPT="$SRC/phonon-40m-multilingual"
COREML="$SRC/coreml-40m-multilingual"
VOICES=(
  "$SRC/voices-intl-male/Trevor.safetensors"
  "$SRC/voices-fr/Marius.safetensors"
)
CKPT_FILES=(config.json default-voice.safetensors model.q8.gguf tokenizer.json)
ANDROID_OUT="assets/phonon"
APPLE_OUT="assets/phonon_coreml"

if [ "${1:-}" = "--check" ]; then
  missing=0
  for f in "${CKPT_FILES[@]}" voices/Trevor.safetensors voices/Marius.safetensors; do
    [ -s "$ANDROID_OUT/$f" ] || { echo "missing $ANDROID_OUT/$f"; missing=1; }
  done
  [ -s "$APPLE_OUT/bundle.json" ] || { echo "missing $APPLE_OUT/bundle.json"; missing=1; }
  if [ -s "$APPLE_OUT/bundle.json" ]; then
    while IFS= read -r f; do
      [ -s "$APPLE_OUT/$f" ] || { echo "missing $APPLE_OUT/$f"; missing=1; }
    done < <(python3 -c "import json;print('\n'.join(f['path'] for f in json.load(open('$APPLE_OUT/bundle.json'))['files']))")
  fi
  [ $missing -eq 0 ] && echo "Phonon assets OK"
  exit $missing
fi

for p in "$CKPT" "$COREML/bundle.json" "${VOICES[@]}"; do
  [ -e "$p" ] || { echo "not found: $p (is the external disk mounted?)" >&2; exit 1; }
done

# Android: the checkpoint the CPU runtime loads, and the voices beside it.
mkdir -p "$ANDROID_OUT/voices"
for f in "${CKPT_FILES[@]}"; do
  cp "$CKPT/$f" "$ANDROID_OUT/$f"
done
cp "$SRC/voices-intl-male/Trevor.safetensors" "$ANDROID_OUT/voices/Trevor.safetensors"
cp "$SRC/voices-fr/Marius.safetensors" "$ANDROID_OUT/voices/Marius.safetensors"

# iOS/macOS: exactly the files bundle.json lists (never the .mlmodelc folders
# an earlier run compiled beside them: Core ML compiles on device), but for the
# voices, which phonon_coreml_voice.py makes and lists.
rm -f "$APPLE_OUT"/voices/*.safetensors
python3 - "$COREML" "$APPLE_OUT" <<'PY'
import json, os, shutil, sys
src, out = sys.argv[1], sys.argv[2]
files = [f['path'] for f in json.load(open(os.path.join(src, 'bundle.json')))['files']]
for rel in files:
    if rel.startswith('voices/'):
        continue
    target = os.path.join(out, rel)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    shutil.copy2(os.path.join(src, rel), target)
PY
uv run --script scripts/phonon_coreml_voice.py \
  "$CKPT/model.q8.gguf" "$COREML/bundle.json" "$APPLE_OUT" "${VOICES[@]}"

echo "Android $(du -sh "$ANDROID_OUT" | cut -f1), Apple $(du -sh "$APPLE_OUT" | cut -f1)"
