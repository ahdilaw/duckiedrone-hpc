# Known limitations and validation status

## Observed on the original Oscar runtime

- All 16 services reported managed after the final restart. The dashboard, controller API, DTPS, KVStore, Zenoh and Matrix listeners were present. Controller status endpoints returned `RUNNING`.
- MAVROS reported `connected: true`; simulated camera and ToF/altitude data were observed. The altitude node calibrated its zero point. Manual simulated lift-off was observed during the project.
- Takeoff requests from an external client were accepted (`climbing to 0.6 m, xy on, 8.0 s`). Acceptance is not independent evidence of reaching or holding the target height. Subsequent nudges were rejected with `not hovering: nudge only in the air`; no complete figure-eight was demonstrated.
- Logs showed stale-height failsafe descent, intermittent sensor timing and altitude overshoot. More CPU resources improved the development environment but did not establish stable flight. The exact root cause remains unresolved. No flight safety thresholds have been relaxed in this package.
- PID heartbeat was not always published; legacy PX4 processes were also present in some earlier sessions. The final script fixes startup order but does not guarantee that every process from older manual runs is removed.

## Newly packaged, not yet validated end-to-end

- Fresh installer and dashboard seed extraction, portable runtime path, pinned image download/checksum verification, and Slurm batch example.
- Original SIF bytes, image source digests, renderer version and full upstream licensing were not supplied. Image identities must be verified before redistribution.
- One stack per node/runtime directory. Fixed ports, `vdi` namespace and local API/process discovery mean concurrent same-user stacks are unsupported. Shared logs/state can collide if a runtime is reused across nodes.
- Local API mutations use GET to match the existing dashboard. No full multi-user authentication or CSRF protection is implemented in the shim. Loopback does not isolate local cluster users. Use only a trusted/isolated node; never expose these endpoints.
- A stored session ID can theoretically be reused; process ownership is not a full identity check. Do not retain stale runtime state across jobs or use repair commands on an armed vehicle.
- The dashboard depends on upstream generated files and package versions. Optional Docker-dependent services remain unavailable; old PHP/dashboard dependencies require review before any public deployment.

This package is a reproducibility and engineering contribution, not a validated flight controller. The original system was demonstrated in simulation only. Do not use it to fly a physical drone.
