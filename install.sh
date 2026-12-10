#!/usr/bin/env bash
set -euo pipefail
umask 077
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$ROOT/duckie-env.sh"
for cmd in apptainer python3 tar curl ss flock; do command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }; done
mkdir -p "$SIF"
if (( $# > 1 )) || [[ "${1:---local}" != --local ]]; then
  echo "Usage: $0 [--local]. Download images separately with ./scripts/download-images.sh." >&2; exit 2
fi
while IFS= read -r image; do
  [[ -s "$SIF/$image" && -f "$SIF/$image" ]] || { echo "Missing image: $SIF/$image. Run ./scripts/download-images.sh first." >&2; exit 1; }
done < "$ROOT/containers/images.txt"
# Optional integrity checks are a separate user step (scripts/verify-images.sh).
"$ROOT/scripts/setup-robot.sh"
"$ROOT/scripts/setup-dashboard.sh"
if [[ ! -e "$SIF/code-api.py" ]]; then cp "$ROOT/patches/code-api.py" "$SIF/code-api.py"; else echo 'Existing Code API preserved.'; fi
for file in "$SIF/dashboard/start.sh" "$SIF/dashboard/launch.sh" "$SIF/dashboard/rosbridge_guest_filter.py" "$SIF/dashboard/user-data/packages/duckietown_duckiedrone/VERSION" "$SIF/code-api.py"; do [[ -s "$file" ]] || { echo "Missing $file" >&2; exit 1; }; done
printf 'Provisioned %s\nRun ./duckie-hpc.sh check and up from a permitted Slurm allocation.\n' "$SIF"
