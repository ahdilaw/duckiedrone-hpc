#!/usr/bin/env bash
set -euo pipefail
umask 077
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$ROOT/duckie-env.sh"
for cmd in apptainer python3 tar sha256sum curl ss flock; do command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }; done
mkdir -p "$SIF"
if [[ "${1:-}" == --download ]]; then
  "$ROOT/scripts/download-images.sh"
elif [[ "${1:-}" == --local ]]; then
  "$ROOT/scripts/verify-images.sh" "$SIF"
else
  echo "Usage: $0 --download | --local (requires reviewed checksums)" >&2; exit 2
fi
"$ROOT/scripts/setup-robot.sh"
"$ROOT/scripts/setup-dashboard.sh"
if [[ ! -e "$SIF/code-api.py" ]]; then cp "$ROOT/patches/code-api.py" "$SIF/code-api.py"; else echo 'Existing Code API preserved.'; fi
for file in "$SIF/dashboard/start.sh" "$SIF/dashboard/launch.sh" "$SIF/dashboard/rosbridge_guest_filter.py" "$SIF/dashboard/user-data/packages/duckietown_duckiedrone/VERSION" "$SIF/code-api.py"; do [[ -s "$file" ]] || { echo "Missing $file" >&2; exit 1; }; done
printf 'Provisioned %s\nRun ./duckie-hpc.sh check and up from a permitted Slurm allocation.\n' "$SIF"
