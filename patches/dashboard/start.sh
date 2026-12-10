#!/bin/bash
set -e

export ROBOT_TYPE=duckiedrone
export ROBOT_HARDWARE=virtual
export VEHICLE_NAME=vdi
export HTTP_PORT=8080

# Run web servers as our existing user.
sed -i '/^user /d' /etc/nginx/nginx.conf

sed -i 's/listen 80 default_server/listen 127.0.0.1:8080 default_server/' \
    /etc/nginx/sites-available/default

sed -i '/listen \[::\]:80/d' \
    /etc/nginx/sites-available/default

sed -i -E '/^listen\.(owner|group)[[:space:]]*=/s/^/;/' \
    /etc/php/7.4/fpm/pool.d/www.conf

# Adapt the original Duckietown launcher.
python3 - <<'PY'
import pathlib, shutil

s = pathlib.Path(shutil.which("dt-launcher-default")).read_text()
s = s[s.index("# configure \\compose\\"):]
s = s.replace("sudo ", "")
s = s.replace("${HOSTNAME}.local", "127.0.0.1")
s = s.replace("${HOSTNAME}", "vdi")

a = s.index("# Start the robot-hosted keyboard controller")
b = s.index("# DTSW-8650")
s = s[:a] + s[b:]

s = s.replace("chown -R ${DT_USER_NAME}:${GNAME} /user-data/databases", ":")

p = pathlib.Path("/adapt/rosbridge_guest_filter.py")
f = pathlib.Path("/code/src/dt-device-dashboard/assets/rosbridge_guest_filter.py").read_text()
f = f.replace('sock.bind(("::", LISTEN_PORT))', 'raise OSError("IPv4 loopback only")')
f = f.replace('"0.0.0.0"', '"127.0.0.1"')
p.write_text(f)

s = s.replace('ROS_FILTER="${DT_PROJECT_PATH}/assets/rosbridge_guest_filter.py"',
              'ROS_FILTER="/adapt/rosbridge_guest_filter.py"')

s = s.replace("dt-exec /compose-entrypoint.sh",
              "php-fpm7.4 -F &\nexec nginx -g 'daemon off;'")

pathlib.Path("/adapt/launch.sh").write_text(s)
PY

exec bash /adapt/launch.sh
