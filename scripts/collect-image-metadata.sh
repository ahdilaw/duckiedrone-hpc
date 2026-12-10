#!/usr/bin/env bash
# Run on the original Oscar image directory. Writes metadata only, never pushes.
set -euo pipefail
umask 077
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SRC=$(realpath "${1:-$HOME/scratch/duckie-sif}")
OUT=${2:-$ROOT/image-review}
mkdir -p "$OUT/inspect"
OUT=$(realpath "$OUT")
: > "$OUT/SHA256SUMS"
: > "$OUT/sizes.tsv"
while IFS= read -r file; do
  [[ -s "$SRC/$file" ]] || { echo "Missing $SRC/$file" >&2; exit 1; }
  echo "Inspecting and hashing $file" >&2
  (cd "$SRC" && sha256sum "$file") >> "$OUT/SHA256SUMS"
  printf '%s\t%s\n' "$file" "$(stat -c '%s' "$SRC/$file")" >> "$OUT/sizes.tsv"
  apptainer inspect --json "$SRC/$file" > "$OUT/inspect/$file.json" || echo "Inspect failed for $file" >&2
  apptainer inspect --deffile "$SRC/$file" > "$OUT/inspect/$file.def" 2>/dev/null || :
done < "$ROOT/containers/images.txt"
echo "Private review files: $OUT. Inspect for secrets and verify upstream licensing before publishing."
