#!/usr/bin/env bash
# Source in every terminal belonging to the same Slurm allocation.
export SIF="${SIF:-$HOME/scratch/duckiedrone-hpc}"
export DUCKIE_RUNTIME_DIR="${DUCKIE_RUNTIME_DIR:-/tmp/duckie-native-$(id -u)-${SLURM_JOB_ID:-nojob}}"
# Activate your Python 3.11/DTS environment separately (see docs/brown-oscar.md).
