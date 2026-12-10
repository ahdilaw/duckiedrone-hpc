#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/duckie-env.sh"
HF_REPO=${HF_REPO:-ahdilaw/duckiedrone-hpc}
HF_REVISION=${HF_REVISION:-main}
command -v hf >/dev/null || { echo 'Install huggingface_hub in your Python environment.' >&2; exit 1; }
mkdir -p "$SIF"
mapfile -t images < "$ROOT/containers/images.txt"
hf download "$HF_REPO" "${images[@]}" --repo-type dataset --revision "$HF_REVISION" --local-dir "$SIF"
printf 'Images downloaded to %s. Next: ./install.sh --local\n' "$SIF"
