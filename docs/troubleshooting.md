# Troubleshooting

From the same allocation, with the intended `SIF` and runtime directory:

```bash
./duckie-hpc.sh status
./duckie-hpc.sh health
ss -lntp
```

| Symptom | Check / response |
|---|---|
| Preflight rejects allocation | Use the surviving Slurm batch/extern step, not the login shell or an ephemeral interactive step. Verify cgroup layout; a different Slurm layout needs a reviewed adaptation. |
| Port already occupied | Identify the owning process and allocation. Stop only your own previous stack after disarming. Do not blindly kill listeners or delete sockets. |
| PX4 cannot connect | Inspect `matrix.log`, `px4.log`, TCP 4560 and `mavros.log`. The final launcher starts Matrix first, waits for PX4 TCP connectivity, then starts MAVROS with PX4 params. |
| MAVROS disconnected | Check `/mavros/state` via health. Disarm before `repair-flight`; it is not a fix for flight instability. |
| Dashboard 502 / stale PHP socket | Inspect dashboard logs. The captured cleanup only targets current-user PHP-FPM processes associated with the same socket and refuses to unlink a live socket. Disarm, then `repair-dashboard`. |
| Auto Hover toggle cannot manage controllers | Check the Code API at `http://127.0.0.1:8086/container/status/pid-controller` and the proxied endpoint at `http://127.0.0.1:8080/code/container/status/pid-controller`. Disarm before repairs or mode changes. |
| Camera/ToF/altitude missing | Inspect `driver-camera`, `driver-tof`, `camera`, `tof`, `altitude` logs and HIL attach output. Ensure the renderer/simulator is active and robot calibration files are present. |
| Height stale / failsafe descent | Stop the simulated flight and disarm. Inspect sensor rates and timestamps, scheduler load and controller logs. Do not increase freshness thresholds merely to make the demo fly. |
| PX4 auto-preflight disarm | Verify mode and arming status in Mission Control; do not bypass safety checks. |
| PID heartbeat missing | The historical health check sometimes returned no message for `/vdi/pid_controller_node/heartbeat`. Investigate with ROS topic listing and controller logs; do not treat a missing topic as proof of a healthy controller. |
| VNC clipboard errors | Reconnect the supported desktop viewer and avoid clipboard synchronization if it causes repeated errors. This is separate from drone control. |

Logs live in `$SIF/logs` and can be read directly or with `./duckie-hpc.sh logs SERVICE`. Keep private logs out of Git. Do not publish hostnames, account details, session credentials or API keys. If a process remains outside the recorded sessions, identify it explicitly; the launcher does not assume ownership of legacy PX4 processes.
