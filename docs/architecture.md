# Architecture

The 16 service names are `dtps`, `kvstore`, `zenoh`, `matrix`, `px4`, `mavros`, `driver-camera`, `driver-tof`, `camera`, `tof`, `altitude`, `code-api`, `optical-flow`, `pid-controller`, `rosbridge`, and `dashboard`. The renderer is a separate foreground GUI process. The stack is single-node and uses the fixed virtual robot namespace `vdi`, `sandbox_drone` map, and `map_0/vehicle_0` simulated agent.

## Integration details

- DTPS switchboard and KVStore are started on loopback instead of relying on Docker DNS; the KVStore UDP responder is also set to loopback.
- ROS 2 Jazzy uses `rmw_zenoh_cpp` and a local Zenoh router. Camera drivers use a shared-memory directory bound into the relevant images.
- The HIL attachment is reproduced through KVStore: `hil/configuration` (dreamwalking disabled) and `hil/connection` (Matrix URL and agent identifier). Camera/ToF ROS interfaces and altitude are launched after the attachment.
- Matrix starts **before PX4**. The launcher locates the SITL executable, runs the upstream gate entrypoint, waits for TCP 4560 to establish, and then launches MAVROS with the PX4 configuration YAML. This order and the MAVROS params file were key fixes in the final Oscar launcher.
- Nginx/PHP-FPM run as the current user with writable config/runtime directories. The dashboard wrapper removes sudo-dependent startup code, rewrites hostnames, skips the Docker-hosted keyboard controller, and preserves the upstream ROS guest filter, configured for IPv4 loopback.
- `code-api.py` provides the existing dashboard's status/start/stop response shape for just two allowed controllers. It probes `/mavros/state` and requires connected/disarmed before controller changes; no automatic arming is implemented. It is a local compatibility shim, not a general secure service API.
- The launcher records process session IDs in `hpc-runtime/<host>-<job>`, stops user-owned recorded sessions, and avoids deleting active sockets. Process discovery of controllers still matches the current user's fixed namespace; do not run concurrent same-user stacks on a node. Code API-spawned sessions are not necessarily marked managed by the shell status command.

## Ports

| Port | Role |
|---|---|
| 11911 | DTPS switchboard HTTP |
| 11411 | KVStore HTTP |
| 7447 | Zenoh router |
| 7501 | Duckiematrix engine HTTP |
| 4560 | Matrix/PX4 TCP connection |
| 14540 UDP | MAVROS/PX4 endpoint |
| 9002 | ROSbridge internal websocket |
| 9001 | ROS guest filter |
| 8086 | Code API compatibility shim |
| 8080 | Dashboard |

The dashboard still includes upstream routes to optional services at 8082, 8084, 8085 and the Docker keyboard controller; this stack does not launch those services. Treat them as unsupported. The intended access pattern is a browser on the same compute-node desktop, not public exposure. Loopback is not an authentication boundary against other users on the same machine. Use a trusted/isolated node and verify actual listeners with `ss`; PX4 and other upstream defaults are not fully security-audited. Never forward raw ROSbridge or the Code API through public tunnels.
