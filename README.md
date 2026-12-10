# Duckiedrone on HPC

Run a virtual Duckiedrone, Duckiematrix, PX4 SITL, ROS 2 and the Duckietown dashboard on a Slurm cluster using Apptainer instead of Docker.

**Status: experimental release candidate (`v0.1.0-rc.1`).** Developed on Brown University's Oscar cluster for a robotics course project. The original stack started all 16 managed services, connected MAVROS to PX4, received simulated sensor data and accepted takeoff requests. Stable hover and multi-step flight were not reliable. The packaging and fresh-install path have not been tested on Oscar yet. This is a simulation project, not a deployment guide for physical drones.

## Why?

Duckietown's virtual robot normally depends on Docker, service discovery and container lifecycle APIs. Shared HPC environments commonly restrict Docker and administrator privileges. This project launches the original components as Apptainer processes, connects them over loopback, and adapts the dashboard to manage ROS nodes without a Docker daemon. No root installation or global Docker service is required by the orchestration layer. Apptainer's permitted fakeroot configuration is still required for PX4.

## Architecture

```mermaid
flowchart TD
    Browser[Dashboard :8080] --> Nginx[Local nginx / PHP-FPM]
    Nginx --> Filter[ROS guest filter :9001]
    Filter --> Bridge[ROSbridge :9002]
    Nginx --> API[Code API :8086]
    API --> Controllers[Optical flow and PID]
    Bridge --> ROS[ROS 2 Jazzy / Zenoh :7447]
    Controllers --> ROS
    ROS --> MAVROS[MAVROS]
    MAVROS --> PX4[PX4 SITL]
    PX4 <--> Matrix[Duckiematrix :7501]
    Matrix --> DTPS[DTPS :11911 / KVStore :11411]
    DTPS --> Sensors[Virtual camera and ToF]
    Sensors --> ROS
    Renderer[Duckiematrix renderer] --> Matrix
```

## Quick start

**Requirements:** Linux x86-64, a permitted single-node Slurm allocation, Apptainer (observed 1.4.5-2.el9), Python 3.11, standard Linux utilities, a graphical desktop for the renderer, and the nine compatible SIF images. We used 12 CPU cores and 32 GB RAM on a GPU node, but this did not guarantee stable flight. Reserve at least 15–20 GB disk for images, cache, dashboard data and logs. The simulator uses fixed ports and a fixed robot namespace, so use a trusted, isolated compute node and run only one stack per node and runtime directory.

### 1. Download the containers and prepare the runtime

The nine SIF images are hosted at [ahdilaw/duckiedrone-hpc on Hugging Face](https://huggingface.co/datasets/ahdilaw/duckiedrone-hpc). Use the images only when their redistribution and use are authorized. If the dataset is private, authorized users must first authenticate with `hf auth login`.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install huggingface_hub duckietown-shell
source ./duckie-env.sh
./scripts/download-images.sh
./install.sh --local
```

The download is a separate step. The installer requires the nine nonempty SIF files but does not require a checksum manifest. To reproduce the original uploaded image set, set `HF_REVISION=673a8863876b34c8a6527b67a128fbc0d9d85feb` before downloading. By default the download script uses `main`, which can change; newer images are not necessarily compatible. Optional checksum verification is documented in [containers/README.md](containers/README.md).

If you already have compatible images, place them in `$SIF` (default `$HOME/scratch/duckiedrone-hpc`) and skip the download. Do not install into a live simulation directory. See [installation](docs/installation.md) for the dashboard seed and Python/DTS setup.

### 2. Start on the compute node

Open a Slurm-backed desktop session (on Oscar, Open OnDemand Desktop). In a terminal on that compute node, from this repository:

```bash
source .venv/bin/activate  # or your existing Python 3.11 environment
source ./duckie-env.sh
./duckie-hpc.sh check
./duckie-hpc.sh up
./duckie-hpc.sh health
```

A nonzero health result is a reason to inspect logs, not to arm. The historical health probe included a PID heartbeat that was not always published; see the known limitations before interpreting the result.

### 3. Open the simulator and dashboard

In a second terminal in the **same allocation**, activate the same Python environment and run:

```bash
./scripts/launch-renderer.sh
```

Open `http://127.0.0.1:8080` in a browser on the compute-node desktop. Locate the simulated drone, check camera, altitude, controller and MAVROS state before using Mission Control. The launcher never automatically arms or takes off. Use only one operator and do not fly a physical vehicle with these scripts.

### 4. Stop

Disarm in Mission Control, verify disarm, and close the renderer. From the same compute-node allocation:

```bash
./duckie-hpc.sh down
```

Do not expose the dashboard, ROSbridge or Code API to the public internet. End the Slurm allocation when done.

## Commands

| Command | Purpose |
| --- | --- |
| `check` | Verify required images/configuration and allocation context |
| `up` | Launch the managed services |
| `status` | Inspect process sessions and listeners |
| `health` | Probe API and ROS topics |
| `logs SERVICE` | Follow a service log |
| `down` | Stop managed services after disarming |
| `restart` | Stop and start the stack after disarming |
| `repair-api` | Restart the local compatibility API (disarm first) |
| `repair-dashboard` | Restart dashboard and clean an orphaned PHP socket (disarm first) |
| `repair-flight` | Repair PX4/MAVROS connection (disarm first; not a hover fix) |

## Documentation

- [Installation and fresh bootstrap](docs/installation.md)
- [Architecture and ports](docs/architecture.md)
- [Brown Oscar setup](docs/brown-oscar.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Known limitations and observed results](docs/known-limitations.md)
- [Container distribution](containers/README.md)
- [Maintainer release checklist](docs/release.md)

## Scope and attribution

This repository contains the HPC adaptation only. The natural-language/MCP integration belongs in a separate project. Duckietown, Duckiematrix, ROS 2, PX4 and their respective upstream projects provide the simulation and flight software; we do not claim authorship of those components. The dashboard launch/filter files are adaptations of the upstream `dt-device-dashboard` image. See [LICENSE.md](LICENSE.md) for the outstanding licensing review. Do not publish or redistribute this candidate until that review is complete.
