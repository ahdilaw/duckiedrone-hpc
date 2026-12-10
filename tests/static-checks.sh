#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT"
while IFS= read -r -d '' f; do bash -n "$f"; done < <(find . -type f \( -name '*.sh' -o -name '*.sbatch' \) -print0)
python3 - <<'PY'
import ast,json,pathlib
p=pathlib.Path('.')
for f in p.rglob('*.py'): ast.parse(f.read_text(),filename=str(f))
manifest=json.loads((p/'containers/manifest.json').read_text())
names=(p/'containers/images.txt').read_text().splitlines()
assert len(names)==9 and set(names)=={i['file'] for i in manifest['images']}
assert (p/'configs/robot/robot_type').read_text().strip()=='duckiedrone'
assert (p/'configs/robot/robot_hardware').read_text().strip()=='virtual'
for kind in ('camera_intrinsic','camera_extrinsic'):
    assert (p/'configs/robot/calibrations'/kind/'vdi.yaml').stat().st_size>0
print('Shell syntax, Python AST, image manifest and robot config: PASS')
PY
# Test checksum helper against small synthetic files, never real images.
T=$(mktemp -d)
trap 'rm -rf -- "$T"' EXIT
while IFS= read -r f; do printf '%s\n' "$f" > "$T/$f"; done < containers/images.txt
(cd "$T" && sha256sum *.sif > SHA256SUMS)
./scripts/verify-images.sh "$T" "$T/SHA256SUMS" >/dev/null
printf 'changed' >> "$T/px4.sif"
if ./scripts/verify-images.sh "$T" "$T/SHA256SUMS" >/dev/null 2>&1; then echo 'ERROR: checksum mismatch accepted' >&2; exit 1; fi
echo 'Checksum positive and negative fixtures: PASS'
