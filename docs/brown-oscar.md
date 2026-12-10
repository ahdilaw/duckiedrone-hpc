# Brown Oscar

The original environment was Brown University's Oscar HPC, using a Slurm-backed Open OnDemand Desktop. Apptainer reported `1.4.5-2.el9`; the Python module used was `python/3.11.11-5e66`. That module identifier is site-specific and may change.

1. Open a Desktop session from the institution's approved Open OnDemand portal. Request one node with a graphical environment, 12 CPU cores and 32 GB RAM as a starting point. A GPU node was used for the demo, but a GPU requirement was not established. Site resource limits, partitions, accounts and availability vary.
2. Open a terminal inside that desktop. Use `hostname`, `echo "$SLURM_JOB_ID"`, and `cat /proc/$$/cgroup` to confirm where the terminal runs. The launcher requires a cgroup containing `/step_batch/` or `/step_extern/`, reflecting the surviving desktop/batch job. Do not start daemons on a login node or in a short-lived `srun` step.
3. Activate your environment:

```bash
module load python/3.11.11-5e66
source ~/duckie-env311/bin/activate  # existing environment, if present
cd /path/to/duckiedrone-hpc
source ./duckie-env.sh
./duckie-hpc.sh check
./duckie-hpc.sh up
./duckie-hpc.sh health
```

4. In another terminal on the same desktop, run `./scripts/launch-renderer.sh` with the same Python/DTS environment. Open Firefox or another browser locally at `http://127.0.0.1:8080`. If an existing Firefox profile points to a different node/session, use a new isolated local profile:

```bash
PROFILE=$(mktemp -d /tmp/firefox-duckie-XXXXXX)
firefox --no-remote --profile "$PROFILE" http://127.0.0.1:8080
```

The `slurm/duckiedrone.sbatch` example is an alternative for a long-lived headless backend; adjust the submission flags according to local policy, activate a suitable Python environment before submission, and arrange a supported graphical session on the same node separately. The batch example has not been tested. Do not use arbitrary public tunnels or disable institutional controls. Disarm and stop services before releasing the allocation.

Oscar-specific Podman experiments and transient tmpfs/VNC state are intentionally not part of the final runtime. The working stack uses Apptainer directly.
