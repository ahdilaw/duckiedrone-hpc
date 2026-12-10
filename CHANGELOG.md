# Changelog

## Installation workflow update

- Separate Hugging Face downloads from local installation; default to the published dataset.
- Make image checksum verification optional for users; retain strict maintainer verification and document the original upload revision.
- Fresh-install validation and licensing review remain outstanding.

## v0.1.0-rc.1 — packaging candidate

- Recover final Oscar 16-service orchestration, virtual robot calibration, Code API and dashboard adaptations.
- Preserve final Matrix/PX4 launch ordering, MAVROS params file, bounded ROS probe, controller disarm check and PHP-FPM cleanup.
- Parameterize runtime root and per-UID/job scratch directory; align Code API with launcher environment; serialize repair-api with other lifecycle operations.
- Add local/Hugging Face installation, exact-image allowlist, checksum generation/verification, metadata collection, binary staging, renderer wrapper, and Slurm example.
- Document historical successes and unresolved hover instability. Fresh installation, exact image provenance and redistribution rights remain open release gates.
