#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$ROOT/duckie-env.sh"
mkdir -p "$SIF/robot/ramdisk"
[[ ! -e "$SIF/robot/config" ]] || { echo 'Robot config already exists; preserving it.'; exit 0; }
cp -a "$ROOT/configs/robot" "$SIF/robot/config"
