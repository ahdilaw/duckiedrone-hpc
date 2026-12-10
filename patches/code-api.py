import os
import re
import json
import time
import signal
import subprocess
import threading
from pathlib import Path
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

SIF = Path(os.environ.get("SIF", str(Path.home() / "scratch/duckiedrone-hpc")))
RUNTIME = Path(os.environ.get("DUCKIE_RUNTIME_DIR", f"/tmp/duckie-native-{os.getuid()}-{os.environ.get('SLURM_JOB_ID', 'nojob')}"))
LOG = SIF / "logs"

NODES = {
    "optical-flow": "optical_flow",
    "pid-controller": "pid_controller",
}

LOCK = threading.Lock()
ENV = dict(os.environ)
ENV.pop("LD_PRELOAD", None)

BASE = [
    "apptainer", "exec", "--cleanenv",
    "--bind", f"{SIF}/robot:/data",
    "--bind", f"{RUNTIME}/dtps:/dtps",
    "--bind", f"{RUNTIME}/dtps:/data/ramdisk/dtps",
    "--bind", f"{RUNTIME}/camera-shm:/dtps-shm",
    "--env", "VEHICLE_NAME=vdi",
    "--env", "ROBOT_HARDWARE=virtual",
    "--env", "ROBOT_TYPE=duckiedrone",
    str(SIF / "dt-ros2-core.sif"),
    "bash", "-c"
]

INIT = """
source /opt/ros/jazzy/setup.bash
source /code/install/setup.bash
export RMW_IMPLEMENTATION=rmw_zenoh_cpp
"""

def processes(name):
    pkg = NODES[name]
    nodes, launchers = [], []

    for p in Path("/proc").iterdir():
        if not p.name.isdigit():
            continue
        try:
            if p.stat().st_uid != os.getuid():
                continue
            args = (p / "cmdline").read_bytes().decode(
                errors="replace").split("\0")

            if f"__ns:=/vdi" in args and any(
                Path(a).name == pkg + "_node" for a in args
            ):
                nodes.append(int(p.name))

            if ("launch" in args and
                pkg in args and
                pkg + "_node.launch.py" in args and
                "robot_name:=vdi" in args):
                launchers.append(int(p.name))
        except OSError:
            pass

    return nodes, launchers

def status(name):
    nodes, launchers = processes(name)
    if nodes:
        return "RUNNING"
    return "UNKNOWN" if launchers else "STOPPED"

def disarmed():
    probe = """
import rclpy
import time
import os
from mavros_msgs.msg import State
from rclpy.qos import qos_profile_sensor_data

rclpy.init()
node = rclpy.create_node("disarm_check")
received = []

sub = node.create_subscription(
    State, "/mavros/state",
    lambda msg: received.append(msg),
    qos_profile_sensor_data
)

deadline = time.monotonic() + 8
while not received and time.monotonic() < deadline:
    rclpy.spin_once(node, timeout_sec=0.5)

safe = bool(received and received[-1].connected
            and not received[-1].armed)

print("DISARMED_CONFIRMED" if safe else "NOT_SAFE", flush=True)
os._exit(0 if safe else 1)
"""

    try:
        r = subprocess.run(
            BASE + [INIT + 'exec python3 -c "$1"',
                    "bash", probe],
            capture_output=True, text=True,
            timeout=15, env=ENV
        )
        output = r.stdout
    except subprocess.TimeoutExpired as e:
        output = e.stdout or b""
        if isinstance(output, bytes):
            output = output.decode(errors="replace")

    safe = "DISARMED_CONFIRMED" in output.splitlines()
    print("Disarm check:", safe, flush=True)
    return safe

def change(action, name):
    nodes, launchers = processes(name)

    if not disarmed():
        raise RuntimeError("Drone must be connected and disarmed")

    if action == "start":
        if not nodes and not launchers:
            pkg = NODES[name]
            with open(LOG / (name + ".log"), "a") as log:
                subprocess.Popen(
                    BASE + [INIT + """
exec ros2 launch --noninteractive "$@"
""", "bash", pkg, pkg + "_node.launch.py",
                            "robot_name:=vdi"],
                    stdout=log, stderr=log,
                    stdin=subprocess.DEVNULL,
                    start_new_session=True, env=ENV
                )

    elif action == "stop":
        if nodes and not launchers:
            raise RuntimeError("Cannot identify ROS launcher")
        for pid in launchers:
            try:
                os.kill(pid, signal.SIGINT)
            except ProcessLookupError:
                pass

    target = "RUNNING" if action == "start" else "STOPPED"

    for _ in range(24):
        if status(name) == target:
            return
        time.sleep(0.5)

    raise RuntimeError(f"{name}: did not reach {target}")

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        try:
            _, action, name = self.path.split("?")[0].strip(
                "/").split("/")[-3:]

            if name not in NODES:
                raise ValueError("Unknown controller")

            if action in ("start", "stop"):
                with LOCK:
                    change(action, name)
            elif action != "status":
                raise ValueError("Unknown action")

            response = {
                "status": "ok",
                "data": {"status": status(name)}
            }
        except Exception as e:
            response = {"status": "error", "message": str(e)}

        body = json.dumps(response).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass

ThreadingHTTPServer(("127.0.0.1", 8086), Handler).serve_forever()
