#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
DIR=${1:-${SIF:-$HOME/scratch/duckiedrone-hpc}}
SUMS=${2:-$ROOT/containers/SHA256SUMS}
[[ -s "$SUMS" ]] || { echo 'Missing reviewed SHA256SUMS; generate from original images first.' >&2; exit 1; }
SUMS=$(realpath "$SUMS")
# Validate exact filenames and digest format before invoking sha256sum.
python3 - "$ROOT/containers/images.txt" "$SUMS" <<'PY'
import pathlib,re,sys
names=pathlib.Path(sys.argv[1]).read_text().splitlines()
lines=pathlib.Path(sys.argv[2]).read_text().splitlines()
if not all(re.fullmatch(r'[0-9a-fA-F]{64} [ *][a-z0-9.-]+\.sif',line) for line in lines):
    sys.exit('Malformed checksum file')
if sorted(line[66:] for line in lines)!=sorted(names):
    sys.exit('Checksum file must contain each required image exactly once')
PY
(cd "$DIR" && sha256sum --strict -c "$SUMS")
