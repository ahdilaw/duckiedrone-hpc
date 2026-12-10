#!/usr/bin/env bash
set -euo pipefail
[[ -n "${DISPLAY:-}" ]] || { echo 'Open a graphical desktop on the same compute node.' >&2; exit 1; }
command -v dts >/dev/null || { echo 'Activate the Duckietown Shell environment first.' >&2; exit 1; }
exec dts matrix run --engine 127.0.0.1 --force-opengl
