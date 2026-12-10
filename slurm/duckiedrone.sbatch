#!/usr/bin/env bash
#SBATCH --job-name=duckiedrone
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=12
#SBATCH --mem=32G
#SBATCH --time=02:00:00
#SBATCH --output=duckiedrone-%j.log
# Example batch job; site-specific partition/account/GPU arguments are passed to sbatch.
# Run from repository root. For the tested visual workflow prefer Open OnDemand Desktop.
set -euo pipefail
cd "$SLURM_SUBMIT_DIR"
source ./duckie-env.sh
./duckie-hpc.sh up
./duckie-hpc.sh health || echo 'Health incomplete; inspect logs before attempting flight.' >&2
# Keep the batch allocation alive. Slurm cancels all processes at allocation end.
# Disarm and explicitly run down within the allocation before scancel.
while sleep 60; do :; done
