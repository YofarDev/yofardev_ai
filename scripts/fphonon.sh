#!/usr/bin/env bash
# Installs the Phonon voice weights into the asset folders the app bundles.
# They are too big for git: run this once per checkout, before building. The app
# also builds and runs without them: it then answers in text only.
#
#   assets/phonon/          Android, Linux: q8 checkpoint + voices/Trevor, Marius
#   assets/phonon_coreml/   iOS, macOS: a Core ML bundle exported from it
#
# Usage: scripts/fphonon.sh           download the Android / Linux files
#        scripts/fphonon.sh --check   verify what is installed, change nothing
#
# The model is gated: accept its terms on its Hugging Face page (below), then
# log in with `hf auth login` or set HF_TOKEN. The voices are open.
#
# Env: HF_TOKEN        a Hugging Face read token.
#      HF_ENDPOINT     a mirror of https://huggingface.co.
#      PHONON_MODELS   a folder to copy from before downloading (or, once per
#                      clone, `git config phonon.models <folder>`). It holds
#                      the two Hugging Face repositories, phonon-40m-multilingual/
#                      and phonon-voices/, and for iOS and macOS the exported
#                      bundle, coreml-40m-multilingual/ (see docs/voice.md).
set -euo pipefail
cd "$(dirname "$0")/.."

MODEL_REPO="gradium/phonon-40m-multilingual"
MODEL_REVISION="6cd789ef4d045ecaaf164e8c49483f90f7346c48"
VOICES_REPO="gradium/phonon-voices"
VOICES_REVISION="bedb08b99d9e5470eb17fc0005b0049c7e54f748"
ENDPOINT="${HF_ENDPOINT:-https://huggingface.co}"
ANDROID_OUT="assets/phonon"
APPLE_OUT="assets/phonon_coreml"

# Pinned like the catalogue of phonon_flutter, which checks the sizes again when
# the app installs them. "<sha256> <installed path> <repo> <revision> <file>"
FILES="
e312ab694d5ec1f79ccea520a2eeec989969ce07e9b4189ae7e9ad8e035ef82e config.json $MODEL_REPO $MODEL_REVISION config.json
dc537478eaadc1a5257fcda2e3501ab81e14c111a5d95a5838f350db2afd0f1a default-voice.safetensors $MODEL_REPO $MODEL_REVISION default-voice.safetensors
a5e8c6060bf927ed367314f21355148fdf4acff6fadb94e49c86bc7182449433 tokenizer.json $MODEL_REPO $MODEL_REVISION tokenizer.json
96fa067813244e0c6c5997b98ec2596b65ec8574b14916b48e97db056ff97e27 model.q8.gguf $MODEL_REPO $MODEL_REVISION model.q8.gguf
dc1341c8937af5534e6bbcc5c0fc5e7c10312229b59061228074f93683fe2261 voices/Trevor.safetensors $VOICES_REPO $VOICES_REVISION voices/0zLApsZfVLLNaEGl.safetensors
a859356200a33faf75c591d24fc0fbb998aa66b53c2120f392ef6305d824ec9d voices/Marius.safetensors $VOICES_REPO $VOICES_REVISION voices/biuhvu17TxVKOcyy.safetensors
"

die() { echo "fphonon: $*" >&2; exit 1; }

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1
}

# is_valid <sha256> <file>
is_valid() { [ -s "$2" ] && [ "$(sha256 "$2")" = "$1" ]; }

# each_file <function>: calls it with the five columns of every line of FILES.
each_file() {
  local sha path repo revision file
  while read -r sha path repo revision file; do
    [ -z "$sha" ] || "$1" "$sha" "$path" "$repo" "$revision" "$file"
  done <<<"$FILES"
}

# place <sha256> <installed path>: moves the .part file into place, checked.
place() {
  local part="$ANDROID_OUT/$2.part"
  is_valid "$1" "$part" || { rm -f "$part"; die "$2 is not the expected file (SHA-256 mismatch)"; }
  mv "$part" "$ANDROID_OUT/$2"
}

# --- Check --------------------------------------------------------------------

check_file() {
  is_valid "$1" "$ANDROID_OUT/$2" && return
  echo "missing or damaged: $ANDROID_OUT/$2"
  ANDROID_STATE="incomplete"
}

apple_state() {
  [ -s "$APPLE_OUT/bundle.json" ] || { echo "not installed"; return; }
  local listed
  listed="$(python3 -c 'import json, sys
print("\n".join(f["path"] for f in json.load(open(sys.argv[1]))["files"]))' "$APPLE_OUT/bundle.json")"
  while IFS= read -r file; do
    [ -s "$APPLE_OUT/$file" ] || { echo "incomplete ($file is missing)"; return; }
  done <<<"$listed"
  echo "ok"
}

check() {
  ANDROID_STATE="ok"
  each_file check_file
  local apple
  apple="$(apple_state)"
  echo "Android / Linux: $ANDROID_STATE"
  echo "iOS / macOS: $apple"
  [ "$ANDROID_STATE" = "ok" ] && [ "$apple" = "ok" ]
}

# --- Download -----------------------------------------------------------------

hf_token() {
  if [ -n "${HF_TOKEN:-}" ]; then
    echo "$HF_TOKEN"
  else
    cat "${HF_HOME:-$HOME/.cache/huggingface}/token" 2>/dev/null || true
  fi
}

download_file() {
  local sha="$1" path="$2" repo="$3" revision="$4" file="$5" status token=""
  # The token goes only where it is needed, and through stdin: a command line
  # shows in `ps`.
  [ "$repo" = "$MODEL_REPO" ] && token="$(hf_token)"
  echo "Downloading $path"
  status="$({ [ -z "$token" ] || printf 'header = "Authorization: Bearer %s"\n' "$token"; } |
    curl --config - --location --silent --show-error --retry 3 \
      --output "$ANDROID_OUT/$path.part" --write-out '%{http_code}' \
      "$ENDPOINT/$repo/resolve/$revision/$file")" || die "could not download $path"
  case "$status" in
    200) place "$sha" "$path" ;;
    401 | 403)
      rm -f "$ANDROID_OUT/$path.part"
      die "access to the model was refused (HTTP $status).
  1. Accept its terms: https://huggingface.co/$MODEL_REPO
  2. Log in with \`hf auth login\`, or set HF_TOKEN to a read token.
  Without the voice the app still runs, in text only."
      ;;
    *) rm -f "$ANDROID_OUT/$path.part"; die "could not download $path (HTTP $status)" ;;
  esac
}

# install_file: keeps a good file, else copies it from $MODELS, else downloads it.
install_file() {
  local sha="$1" path="$2" repo="$3" file="$5"
  is_valid "$sha" "$ANDROID_OUT/$path" && return
  local source="$MODELS/${repo##*/}/$file"
  if [ -n "$MODELS" ] && [ -e "$source" ]; then
    echo "Copying $path"
    cp "$source" "$ANDROID_OUT/$path.part"
    place "$sha" "$path"
  else
    download_file "$@"
  fi
}

# --- Core ML bundle -----------------------------------------------------------

# Exactly the files bundle.json lists (never the .mlmodelc folders an earlier run
# compiled beside them), but for the voices: phonon_coreml_voice.py makes and
# lists those.
install_apple() {
  local source="$MODELS/coreml-40m-multilingual"
  rm -f "$APPLE_OUT"/voices/*.safetensors
  python3 - "$source" "$APPLE_OUT" <<'PY'
import json, os, shutil, sys
src, out = sys.argv[1], sys.argv[2]
with open(os.path.join(src, "bundle.json")) as f:
    files = [entry["path"] for entry in json.load(f)["files"]]
for rel in files:
    if rel.startswith("voices/"):
        continue
    target = os.path.join(out, rel)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    shutil.copy2(os.path.join(src, rel), target)
PY
  uv run --script scripts/phonon_coreml_voice.py \
    "$ANDROID_OUT/model.q8.gguf" "$source/bundle.json" "$APPLE_OUT" \
    "$ANDROID_OUT/voices/Trevor.safetensors" "$ANDROID_OUT/voices/Marius.safetensors"
}

# ------------------------------------------------------------------------------

case "${1:-}" in
  "") ;;
  --check) check; exit ;;
  *) echo "usage: scripts/fphonon.sh [--check]" >&2; exit 64 ;;
esac

mkdir -p "$ANDROID_OUT/voices"
MODELS="${PHONON_MODELS:-$(git config --get phonon.models || true)}"
[ -z "$MODELS" ] || [ -d "$MODELS" ] || die "not found: $MODELS (PHONON_MODELS or git config phonon.models)"
each_file install_file
if [ -n "$MODELS" ] && [ -e "$MODELS/coreml-40m-multilingual/bundle.json" ]; then
  install_apple
elif [ ! -s "$APPLE_OUT/bundle.json" ]; then
  echo "iOS and macOS need a Core ML bundle exported on a Mac: see docs/voice.md."
fi
echo "Voice installed."
