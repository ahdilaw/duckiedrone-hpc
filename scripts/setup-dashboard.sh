#!/usr/bin/env bash
# Fresh bootstrap; never overwrite an existing dashboard.
set -euo pipefail
umask 077
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/duckie-env.sh"
D="$SIF/dashboard"
[[ ! -e "$D" ]] || { echo 'Dashboard already exists; preserving it. Inspect its packages and configs manually.'; exit 0; }
[[ -s "$SIF/dashboard-fast.sif" ]] || { echo 'Missing dashboard-fast.sif' >&2; exit 1; }
T=$(mktemp -d "$SIF/dashboard.setup.XXXXXX")
trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/etc" "$T/user-data" "$T/run/php" "$T/log/nginx" "$T/lib/nginx" "$T/lib/php"
# Rehydrate stock files from the exact image rather than copying host-specific symlinks.
env -u LD_PRELOAD apptainer exec --cleanenv --contain "$SIF/dashboard-fast.sif" tar -C /etc -cf - nginx php/7.4 | tar --no-same-owner -C "$T/etc" -xf -
if [[ -n "${DASHBOARD_SEED:-}" ]]; then
  # Only use a locally reviewed, clean dashboard seed. Never distribute account databases.
  [[ -d "$DASHBOARD_SEED/packages/duckietown_duckiedrone" ]] || { echo 'Invalid DASHBOARD_SEED' >&2; exit 1; }
  cp -a "$DASHBOARD_SEED/." "$T/user-data/"
else
  env -u LD_PRELOAD apptainer exec --cleanenv --contain "$SIF/dashboard-fast.sif" tar -C /user-data -cf - . | tar --no-same-owner -C "$T/user-data" -xf -
fi
[[ -s "$T/user-data/packages/duckietown_duckiedrone/VERSION" ]] || { echo 'Image has no initialized drone package; see docs/installation.md for seed requirements.' >&2; exit 1; }
cp "$ROOT/configs/nginx/nginx.conf" "$T/etc/nginx/nginx.conf"
cp "$ROOT/configs/nginx/default" "$T/etc/nginx/sites-available/default"
cp "$ROOT/configs/php/www.conf" "$T/etc/php/7.4/fpm/pool.d/www.conf"
cp "$ROOT/patches/dashboard/"*.sh "$ROOT/patches/dashboard/"*.py "$T/"
chmod u+x "$T/"*.sh
mv -T "$T" "$D"
trap - EXIT
