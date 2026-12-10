#!/usr/bin/env bash
set -euo pipefail
umask 077
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SRC=$(realpath "${1:?Provide original SIF directory}")
OUT=${2:?Provide new staging directory}
[[ ! -e "$OUT" ]] || { echo 'Refusing to reuse an existing staging directory.' >&2; exit 1; }
"$ROOT/scripts/verify-images.sh" "$SRC"
mkdir -m 700 -p "$OUT"
while IFS= read -r f; do
    ln "$SRC/$f" "$OUT/$f" 2>/dev/null || cp --reflink=auto "$SRC/$f" "$OUT/$f"
done < "$ROOT/containers/images.txt"
cp "$ROOT/containers/manifest.json" "$ROOT/containers/SHA256SUMS" "$OUT/"
cp "$ROOT/huggingface/README.md" "$OUT/README.md"
"$ROOT/scripts/verify-images.sh" "$OUT"
echo "Staged $OUT. Review licenses, manifest, README, and image contents before manual upload."
