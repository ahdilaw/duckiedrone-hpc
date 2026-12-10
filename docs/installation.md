# Installation

## Environment

Use an administrator-provided Apptainer installation; no sudo is expected. The PX4 launch uses `--contain --fakeroot --ignore-fakeroot-command --writable-tmpfs`. This assumes the cluster permits the corresponding user namespace/fakeroot mode. If it does not, ask the cluster administrator; do not bypass institutional policy.

Prepare Python 3.11 on the cluster and install the Duckietown Shell and Hugging Face client into a virtual environment. Select the `ente` profile using the official DTS setup instructions: <https://docs.duckietown.com/ente/duckietown-manual/10-setup/02-software/duckietown-shell-dts-installation.html>. Follow the official Duckiematrix renderer setup for your account and platform. A fresh renderer install may require approved network access and additional platform dependencies. The exact DTS/renderer versions have not yet been recovered. Do not assume the SIF collection includes the GUI renderer.

`SIF` is the runtime root (default `$HOME/scratch/duckiedrone-hpc`). It holds both images and writable runtime data; do not share it between simultaneous allocations. Use a fresh root for installation and keep the original Oscar directory untouched. `DUCKIE_RUNTIME_DIR` is the node-local scratch path for DTPS sockets and camera shared memory; default includes UID and job ID. Set the same environment in every terminal. For an existing historical stack the old path was `/tmp/duckie-native`; do not mix it with the new runtime layout.

## Images

The nine images must be from the same known-compatible release. Download them separately with `./scripts/download-images.sh`, which defaults to `ahdilaw/duckiedrone-hpc` on Hugging Face and the `main` revision. Authorized users of a private dataset must first authenticate. Set `HF_REVISION=673a8863876b34c8a6527b67a128fbc0d9d85feb` for the original uploaded version, or set `HF_REPO` and `HF_REVISION` for another compatible image set. `./install.sh --local` checks that each required image exists and is nonempty; it does not hash the images. Optional checksum verification is documented in [container distribution](../containers/README.md). Use a fresh runtime root when changing image releases, since existing dashboard configuration is preserved.

## Dashboard seed

The original dashboard was already initialized. Its `user-data` tree was listed in the export inventory but its bytes were **not included**. In particular, it contained the `duckietown_duckiedrone` package, compose databases and installed elFinder dependencies. The new bootstrap attempts to extract `/user-data` plus stock nginx and PHP configuration directly from `dashboard-fast.sif`; it then installs the exact recovered configuration overrides and wrapper. It stops if the Duckiedrone package version file is absent. This bootstrap is a new implementation, not an observed successful fresh install.

Check the image without starting any services:

```bash
apptainer exec --cleanenv --contain "$SIF/dashboard-fast.sif" bash -c '
  ls -ld /user-data /user-data/packages/duckietown_duckiedrone
  test -s /user-data/packages/duckietown_duckiedrone/VERSION
  command -v dt-launcher-default
'
```

If `/user-data` in the image is not populated, initialize the stock dashboard using its documented upstream setup on a permitted machine, then supply a reviewed, clean initialized directory as `DASHBOARD_SEED=/path/to/clean/user-data`. For an internal test, the existing original Oscar directory may be used as a local seed only after checking for private data and ensuring it is not being written by a running service. Do not publish a raw dashboard database or user directory. The release is blocked until an empty-runtime bootstrap is tested, or a clean redistributable seed/initialization procedure is established.

The launcher regenerates `launch.sh` and `rosbridge_guest_filter.py` from the installed image at each startup; the captured generated files are retained for reference, not used as a substitute for a matching upstream image. If the original launcher changes, its string-based adaptation may fail. First-run elFinder installation may contact Composer repositories; prepare this dependency in a permitted environment or use a clean seed with it already installed. Do not weaken guest filtering or auth to get the UI working.

## Install behavior

The installer preserves existing robot config, dashboard and Code API instead of overwriting them. It does not launch services, allocate resources, install system packages or automatically arm. It does not guarantee that every existing file matches the release; use a fresh directory for validation. `setup-dashboard.sh` stages files before moving the new dashboard into place. Container-internal absolute symlinks in extracted nginx/PHP configurations must be preserved; they resolve in the container, not necessarily on the host.
