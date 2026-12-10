#!/usr/bin/env bash
# Duckiedrone on Oscar: restart the already-provisioned native stack.
# No sudo, no image pulls, no global process kills, no automatic arming.
set -Ee -o pipefail
export SIF=${SIF:-$HOME/scratch/duckiedrone-hpc}
umask 077
LOG=$SIF/logs
D=$SIF/dashboard
R=${DUCKIE_RUNTIME_DIR:-/tmp/duckie-native-$(id -u)-${SLURM_JOB_ID:-nojob}}
export DUCKIE_RUNTIME_DIR="$R"
STATE=$SIF/hpc-runtime/$(hostname -s)-${SLURM_JOB_ID:-nojob}
mkdir -p "$LOG" "$STATE"
# Local overrides for commands that differed in the original session.
# Optional: define launch_px4, launch_mavros, launch_rosbridge, launch_dashboard.
OVERRIDES=$SIF/hpc-overrides.sh
A=(env -u LD_PRELOAD apptainer exec --cleanenv)
B=(--bind "$SIF/robot:/data" --bind "$R/dtps:/dtps" --bind "$R/dtps:/data/ramdisk/dtps" --bind "$R/camera-shm:/dtps-shm" --env VEHICLE_NAME=vdi --env ROBOT_HARDWARE=virtual --env ROBOT_TYPE=duckiedrone)
export APPTAINERENV_DTPS_BASE_SWITCHBOARD=http://127.0.0.1:11911/
export APPTAINERENV_DTPS_BASE_KVSTORE=http://127.0.0.1:11411/
PYINIT='for d in /code/src/*/packages /code/src/*/libraries/*/src; do [ ! -d "$d" ] || export PYTHONPATH="$d:$PYTHONPATH"; done'
ROSINIT='source /opt/ros/jazzy/setup.bash; source /code/install/setup.bash; export RMW_IMPLEMENTATION=rmw_zenoh_cpp; '
ORDER=(dtps kvstore zenoh px4 matrix mavros driver-camera driver-tof camera tof altitude optical-flow pid-controller rosbridge code-api dashboard)
# Controllers can also be started/restarted by the existing Code API.
# Match only exact namespace + executable in our own processes.
controller_pids() {
  python3 - "$1" <<'PY'
import os,sys,pathlib
pkg={'optical-flow':'optical_flow','pid-controller':'pid_controller'}[sys.argv[1]]
for p in pathlib.Path('/proc').iterdir():
    if not p.name.isdigit(): continue
    try:
        if p.stat().st_uid != os.getuid(): continue
        a=(p/'cmdline').read_bytes().decode(errors='replace').split('\0')
        if '__ns:=/vdi' in a and any(pathlib.Path(x).name==pkg+'_node' for x in a): print(p.name)
    except OSError: pass
PY
}
fail(){ echo "ERROR: $*" >&2; exit 1; }
require_batch(){
  grep -Eq '/step_(batch|extern)/' /proc/$$/cgroup || fail 'Run from the surviving Slurm batch step (not an srun interactive step).'
}
port(){ ss -lntH | awk -v p=":$1" '$4 ~ (p "$"){found=1} END{exit !found}'; }
http(){ curl -fs --max-time 3 "$1" >/dev/null; }
wait_for(){ local name=$1; shift; local i; for ((i=0;i<45;i++)); do if "$@"; then echo "READY $name"; return; fi; sleep 1; done; fail "$name did not become ready; inspect $LOG/$name.log"; }
# Track each process session, not just the wrapper PID. Scope termination to sessions we own.
owned(){ local n=$1; [[ -s "$STATE/$n.sid" ]] || return 1; local sid; read -r sid < "$STATE/$n.sid"; [[ $sid =~ ^[0-9]+$ ]] || return 1; ps -u "$USER" -o sid=,stat= | awk -v s="$sid" '$1==s && $2 !~ /^Z/{f=1} END{exit !f}'; }
start(){
  local n=$1; shift
  if owned "$n"; then echo "KEEP  $n (managed)"; return; fi
  if [[ -f "$LOG/$n.log" ]]; then cp -p "$LOG/$n.log" "$LOG/$n.previous.log"; fi
  python3 - "$STATE/$n.sid" "$LOG/$n.log" "$@" <<'PY'
import os,sys,subprocess,pathlib
sid,log,*argv=sys.argv[1:]
with open(log,'w') as f:
    p=subprocess.Popen(argv, stdin=subprocess.DEVNULL,stdout=f,stderr=subprocess.STDOUT,start_new_session=True)
pathlib.Path(sid).write_text(str(p.pid)+'\n')
PY
  echo "START $n"
}
stop(){
  local n=$1 sid p i
  if ! owned "$n"; then rm -f "$STATE/$n.sid"; return; fi
  read -r sid < "$STATE/$n.sid"
  # Signal only user-owned members of the recorded session.
  for sig in TERM KILL; do
    while read -r p; do [[ -z $p ]] || kill -s "$sig" "$p" 2>/dev/null || :; done < <(ps -u "$USER" -o pid=,sid=,stat= | awk -v s="$sid" '$2==s && $3 !~ /^Z/{print $1}')
    for ((i=0;i<8;i++)); do owned "$n" || break; sleep 1; done
    owned "$n" || break
  done
  if owned "$n"; then echo "WARN $n still alive" >&2; return 1; fi
  rm -f "$STATE/$n.sid"; echo "STOP  $n"
}
preflight(){
  require_batch
  local f
  for f in matrix px4 dtps kvstore drivers dt-ros2-commons dt-ros2-interface dt-ros2-core dashboard-fast; do
    [[ -s "$SIF/$f.sif" ]] || fail "Missing $SIF/$f.sif (not downloading automatically)"
  done
  for f in "$D/user-data/packages/duckietown_duckiedrone/VERSION" "$D/start.sh" "$D/launch.sh" "$D/rosbridge_guest_filter.py" "$SIF/code-api.py"; do [[ -s "$f" ]] || fail "Missing existing patch: $f"; done
  [[ -d "$SIF/robot/config" ]] || fail 'Missing saved robot configuration'
  for f in camera_intrinsic camera_extrinsic; do
    local dir=$SIF/robot/config/calibrations/$f
    if [[ ! -s "$dir/vdi.yaml" && -s "$dir/vdrone2.yaml" ]]; then cp "$dir/vdrone2.yaml" "$dir/vdi.yaml"; fi
    [[ -s "$dir/vdi.yaml" ]] || fail "Missing $dir/vdi.yaml"
  done
  mkdir -p "$R/dtps/node" "$R/camera-shm" "$SIF/robot/ramdisk" "$D/run" "$D/log" "$D/lib/nginx" "$D/lib/php"
  echo 'Preflight OK: existing images, configs and dashboard patches.'
}
launch_px4(){
  start px4 "${A[@]}" --contain --fakeroot --ignore-fakeroot-command --writable-tmpfs --pwd / --bind "$SIF/robot/config:/data/config:ro" "$SIF/px4.sif" bash -c 'set -e; bin=$(find / -xdev -path "*/build/px4_sitl_default/bin/px4" -print -quit); test -n "$bin"; cd "${bin%/build/px4_sitl_default/bin/px4}"; exec /usr/local/bin/dt-px4-gate-entrypoint.sh -d'
}
launch_mavros(){
  # Reconstructed standard MAVROS invocation; exact launch wrapper was not recovered.
  start mavros "${A[@]}" "$SIF/dt-ros2-interface.sif" bash -c 'source /opt/ros/jazzy/setup.bash; export RMW_IMPLEMENTATION=rmw_zenoh_cpp; exec ros2 run mavros mavros_node --ros-args -p fcu_url:=udp://127.0.0.1:14540@ --params-file "$DT_PROJECT_PATH/assets/mavros/px4_config.yaml"'
}
launch_rosbridge(){
  # Reconstructed launcher with the original port/address; dashboard filter remains unchanged.
  start rosbridge "${A[@]}" "$SIF/dt-ros2-interface.sif" bash -c 'source /opt/ros/jazzy/setup.bash; export RMW_IMPLEMENTATION=rmw_zenoh_cpp; exec ros2 launch rosbridge_server rosbridge_websocket_launch.xml port:=9002 address:=127.0.0.1'
}
cleanup_php(){
  python3 - "$D/run/php/php7.4-fpm.sock" <<'PHPFIX'
import os, sys, signal, time, socket
from pathlib import Path

sock = Path(sys.argv[1])

for p in Path("/proc").iterdir():
    if not p.name.isdigit():
        continue
    try:
        if p.stat().st_uid != os.getuid():
            continue
        cmd = (p / "cmdline").read_bytes()
        if b"php-fpm: master process" not in cmd:
            continue
        if not os.path.samefile(
            p / "root/run/php/php7.4-fpm.sock", sock
        ):
            continue
        print("Stopping orphaned PHP-FPM:", p.name)
        os.kill(int(p.name), signal.SIGTERM)
    except OSError:
        pass

for _ in range(15):
    if not sock.exists():
        break
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(1)
        try:
            client.connect(str(sock))
        except ConnectionRefusedError:
            sock.unlink(missing_ok=True)
            break
        except FileNotFoundError:
            break
    time.sleep(1)
else:
    sys.exit("PHP socket still active; refusing to remove it")
PHPFIX
}

launch_dashboard(){
  if ! owned dashboard; then cleanup_php; fi

  start dashboard "${A[@]}" --contain \
    --bind "$D:/adapt" --bind "$D/etc/nginx:/etc/nginx" --bind "$D/etc/php/7.4:/etc/php/7.4" \
    --bind "$D/user-data:/user-data" --bind "$D/run:/run" --bind "$D/log:/var/log" \
    --bind "$D/lib/nginx:/var/lib/nginx" --bind "$D/lib/php:/var/lib/php" --bind "$SIF/robot:/data" \
    "$SIF/dashboard-fast.sif" bash /adapt/start.sh
}
launch_node(){ local n=$1 image=$2; shift 2; start "$n" "${A[@]}" "${B[@]}" --env DT_CAMERA_SHM_IN_PATH=/dtps-shm/front_center "$SIF/$image.sif" bash -c "$ROSINIT $PYINIT; exec ros2 launch --noninteractive \"\$@\"" bash "$@"; }
launch_driver(){ local n=$1; shift; start "$n" "${A[@]}" "${B[@]}" --env DT_CAMERA_SHM_OUT_PATH=/dtps-shm/front_center "$SIF/drivers.sif" bash -c 'cd "$DT_PROJECT_PATH"; export PYTHONPATH="$PWD:$PYTHONPATH"; '"$PYINIT"'; exec python3 -m "$@"' bash "$@"; }
attach(){
  "${A[@]}" "$SIF/matrix.sif" bash -c 'cd /code/src/dt-duckiematrix; export PYTHONPATH="$PWD:$PYTHONPATH"; '"$PYINIT"'; exec python3 -' <<'PY'
import requests
from duckietown_messages.simulation.hil.connection.configuration import HILConnectionConfiguration
from duckietown_messages.simulation.hil.configuration import HILConfiguration
from duckietown_messages.network.dtps.context import DTPSContextMsg
base='http://127.0.0.1:11411'
def set_key(key,value):
    url=f'{base}/data/{key}/'
    if requests.head(url,timeout=10).status_code==200:
        r=requests.post(url,json=value.dict(),timeout=10)
    else:
        r=requests.post(f'{base}/define/',json={'key':key,'value':value.dict(),'persist':False},timeout=10)
    r.raise_for_status(); print(key,r.status_code)
set_key('hil/configuration',HILConfiguration(dreamwalking=False))
set_key('hil/connection',HILConnectionConfiguration(simulator=DTPSContextMsg(name='duckiematrix',urls=['http://127.0.0.1:7501/'],path='/robot/'),agent_name='map_0/vehicle_0'))
PY
}
ros_echo(){ timeout -k 3s 25s "${A[@]}" "$SIF/dt-ros2-interface.sif" bash -c "$ROSINIT exec timeout -k 3s 15s ros2 topic echo \"\$@\" --once --qos-reliability best_effort" bash "$@"; }
up(){
  preflight
  # Refuse unknown live listeners rather than spawn duplicates or remove active sockets.
  local pair n p
  for pair in dtps:11911 kvstore:11411 zenoh:7447 matrix:7501 rosbridge:9002 code-api:8086 dashboard:8080; do
    n=${pair%:*}; p=${pair#*:}; if port "$p" && ! owned "$n"; then fail "Port $p already occupied by an unmanaged service ($n). Inspect status first."; fi
  done
  if ! owned dtps; then
    if ss -lxH | grep -Fq "$R/dtps/switchboard.sock"; then fail 'Switchboard socket is active'; fi
    rm -f "$R/dtps/switchboard.sock"
  fi
  start dtps env -u LD_PRELOAD apptainer run --cleanenv --bind "$R/dtps:/dtps" "$SIF/dtps.sif" --tcp-port 11911 --tcp-host 127.0.0.1 --unix-path /dtps/switchboard.sock
  wait_for dtps http http://127.0.0.1:11911/dtps/topic_list/
  if ! owned kvstore; then
    if ss -lxH | grep -Fq "$R/dtps/kvstore.sock"; then fail 'KVStore socket is active'; fi
    rm -f "$R/dtps/kvstore.sock"
  fi
  start kvstore "${A[@]}" --bind "$SIF/robot:/data" --bind "$R/dtps:/dtps" --env VEHICLE_NAME=vdi "$SIF/kvstore.sif" bash -c 'cd "$DT_PROJECT_PATH"; export PYTHONPATH="$PWD:$PYTHONPATH"; '"$PYINIT"'; exec python3 -c "$1"' bash 'import asyncio,argparse; import kvstore.main as m; m.UDP_RESPONDER_HOST="127.0.0.1"; asyncio.run(m.KVStore(argparse.Namespace(host="127.0.0.1",port=11411)).run())'
  wait_for kvstore http http://127.0.0.1:11411/dtps/topic_list/
  start zenoh "${A[@]}" "$SIF/dt-ros2-commons.sif" bash -c 'source /opt/ros/jazzy/setup.bash; export ZENOH_ROUTER_ID=duckiedrone_router; export ZENOH_CONFIG_OVERRIDE="listen/endpoints=[\"tcp/127.0.0.1:7447\"]"; exec ros2 run rmw_zenoh_cpp rmw_zenohd'
  wait_for zenoh port 7447
  start matrix "${A[@]}" "$SIF/matrix.sif" bash -c 'cd /code/src/dt-duckiematrix; export PYTHONPATH="$PWD:$PYTHONPATH"; '"$PYINIT"'; exec python3 -m duckiematrix_engine.main --mode realtime --map sandbox_drone --hostname 127.0.0.1 --mavlink-mode direct'
  wait_for matrix http http://127.0.0.1:7501/dtps/topic_list/
  launch_px4
  wait_for px4-matrix px4_connected
  launch_mavros
  launch_driver driver-camera camera_driver_node.virtual --sensor-name front_center --config duckiedrone/virtual/front_center/default
  launch_driver driver-tof tof_driver_node.main --sensor-name bottom --config duckiedrone/bottom/default
  attach
  launch_node camera dt-ros2-interface camera_driver camera_driver.launch.py robot_name:=vdi
  launch_node tof dt-ros2-interface tof_driver tof_driver.launch.py robot_name:=vdi sensor_name:=bottom
  launch_node altitude dt-ros2-core altitude altitude_node.launch.py robot_name:=vdi
  start code-api python3 "$SIF/code-api.py"
  wait_for code-api port 8086
  # Do not create duplicate controller nodes if the API already started them.
  [[ -n $(controller_pids optical-flow) ]] || launch_node optical-flow dt-ros2-core optical_flow optical_flow_node.launch.py robot_name:=vdi
  [[ -n $(controller_pids pid-controller) ]] || launch_node pid-controller dt-ros2-core pid_controller pid_controller_node.launch.py robot_name:=vdi
  launch_rosbridge
  wait_for rosbridge port 9002
  launch_dashboard
  wait_for dashboard port 8080
  echo 'Startup complete; run health before attempting any simulated flight.'
  status
}
status(){
  local n p
  for n in "${ORDER[@]}"; do if owned "$n"; then printf '%-18s %s\n' "$n" MANAGED; else printf '%-18s %s\n' "$n" 'not managed'; fi; done
  for p in 7447 7501 8080 8086 9001 9002 11411 11911; do if port "$p"; then echo "port $p LISTENING"; else echo "port $p down"; fi; done
  echo 'PX4 processes:'; pgrep -a -u "$USER" -x px4 || :
  for n in optical-flow pid-controller; do echo "$n node PIDs: $(controller_pids "$n" | xargs)"; done
}
health(){
  local failed=0 n out
  for n in optical-flow pid-controller; do
    echo "API $n:"
    if out=$(curl -fsS --max-time 5 "http://127.0.0.1:8080/code/container/status/$n"); then
      echo "$out"; python3 -c 'import json,sys; d=json.loads(sys.argv[1]); sys.exit(not (d.get("status")=="ok" and d.get("data",{}).get("status")=="RUNNING"))' "$out" || failed=1
    else failed=1; fi
  done
  for n in /mavros/state /vdi/camera_node/image/compressed /vdi/bottom_tof_driver_node/range /vdi/altitude_node/altitude /vdi/optical_flow_node/heartbeat /vdi/pid_controller_node/heartbeat; do
    echo "ROS $n:"
    local args=("$n"); [[ $n != */compressed ]] || args+=(--field format)
    if out=$(ros_echo "${args[@]}" 2>&1); then
      printf '%s\n' "$out" | sed -n '1,20p'
      if [[ $n == /mavros/state ]] && ! grep -q '^connected: true$' <<< "$out"; then failed=1; fi
    else echo "$out"; failed=1; fi
  done
  return "$failed"
}
down(){
  require_batch
  # Stop only this stack and only when explicitly requested, in simulation.
  # The API can spawn its own controller sessions. Ask it to stop those before shutdown.
  if port 8086 && owned code-api; then
    local n out
    for n in pid-controller optical-flow; do
      if [[ -n $(controller_pids "$n") ]]; then
        out=$(curl -fs --max-time 35 "http://127.0.0.1:8086/container/stop/$n" || :)
        if ! python3 -c 'import json,sys; sys.exit(json.loads(sys.argv[1]).get("status")!="ok")' "$out" 2>/dev/null; then
          fail "Controller stop refused ($n). Disarm in Mission Control first. API: $out"
        fi
      fi
    done
  elif [[ -n $(controller_pids pid-controller) || -n $(controller_pids optical-flow) ]]; then
    fail 'Controllers alive but managed API unavailable. Disarm simulation and restore API before down.'
  fi
  local i
  for ((i=${#ORDER[@]}-1;i>=0;i--)); do stop "${ORDER[i]}"; done
  if pgrep -u "$USER" -x px4 >/dev/null; then echo 'Legacy PX4 remains alive (not started by this script).'; fi
  echo 'Stopped managed services. Images, configs, logs and existing Podman VDI were preserved.'
}

px4_connected(){
  ss -ntH state established '( sport = :4560 or dport = :4560 )' |
    awk 'END{exit NR==0}'
}

repair_flight(){
  preflight
  owned matrix || fail 'Matrix is not running'
  stop mavros
  launch_px4
  wait_for px4-matrix px4_connected
  launch_mavros
  sleep 8
  health
}

[[ ! -f "$OVERRIDES" ]] || source "$OVERRIDES"
case "${1:-status}" in up|down|restart|check|repair-api|repair-dashboard|repair-flight) exec 9>"$STATE/lock"; flock -n 9 || fail "Another stack operation is in progress";; esac
case "${1:-status}" in
  check) preflight;;
  up) up;;
  down) down;;
  restart) down; up;;
  status) status;;
  repair-flight) repair_flight;;
  repair-api)
    require_batch
    stop code-api
    start code-api python3 "$SIF/code-api.py"
    wait_for code-api port 8086
    ;;
  repair-dashboard)
    require_batch
    stop dashboard
    cleanup_php
    launch_dashboard
    wait_for dashboard port 8080
    ;;
  health) health;;
  logs) shift; tail -n 60 -F "$LOG/${1:-matrix}.log";;
  *) echo "Usage: $0 {check|up|down|restart|status|health|repair-api|repair-dashboard|repair-flight|logs SERVICE}"; exit 2;;
esac
