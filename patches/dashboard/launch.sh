# configure \compose\
echo "Configuring \\compose\\ ..."
compose configuration/set --package core \
    navbar_title=vdi \
    logo_white=/d/data/duckietown/images/logo.png \
    logo_black=/d/data/duckietown/images/logo.png \
    logo_white_small=/d/data/duckietown/images/logo.png \
    logo_black_small=/d/data/duckietown/images/logo.png \
    "navbar_subtitle=(${ROBOT_TYPE})" \
    "website_name=${ROBOT_TYPE^} Dashboard"

# configure \compose\
compose configuration/set --package core \
    guest_default_page=robot \
    user_default_page=profile \
    supervisor_default_page=profile \
    administrator_default_page=profile \
    login_enabled=1 \
    cache_enabled=1 \
    check_updates=0 \
    theme=core:modern \
    favicon=duckietown

# the shared duckietown_duckiebot pages resolve the robot name and expand
# `~` topics using these settings, including on forwarded localhost sessions
compose configuration/set --package duckietown_duckiebot \
    duckiebot_name=vdi \
    duckiebot_hostname=127.0.0.1

# configure theme
compose theme/set \
    colors/primary/background=#2c5686 \
    colors/primary/foreground=#bceaff \
    colors/secondary/background=#ffc611 \
    colors/secondary/foreground=#1e1e1e \
    colors/tertiary=#646464

# disable unused pages
compose page/disable --package core \
    --page api
compose page/disable --package data \
    --page data-viewer
compose page/disable --package vscode \
    --page vscode
compose page/disable --package duckietown_duckiebot \
    --page desktop

# configure 'elfinder' package
compose configuration/set --package elfinder \
    mounts/mount0/driver=LocalFileSystem \
    mounts/mount0/enabled=1 \
    mounts/mount0/alias=data \
    mounts/mount0/path=/data

# fix elfinder dependencies (install secure version and create symlinks)
ELFINDER_PKG_DIR=/user-data/packages/elfinder
ELFINDER_COMPOSER_DIR=${ELFINDER_PKG_DIR}/data/private/composer
ELFINDER_PUBLIC_DIR=${ELFINDER_PKG_DIR}/data/public
ELFINDER_PRIVATE_DIR=${ELFINDER_COMPOSER_DIR}/vendor/studio-42/elfinder

if [ ! -f "${ELFINDER_COMPOSER_DIR}/vendor/autoload.php" ]; then
    echo "Installing elfinder dependencies..."
    mkdir -p "${ELFINDER_COMPOSER_DIR}"
    # Install latest secure version of elfinder (2.1.66 or newer)
    composer require --no-audit -d ${ELFINDER_COMPOSER_DIR} -- studio-42/elfinder:^2.1.66
    
    # Create symbolic links for static assets
    mkdir -p "${ELFINDER_PUBLIC_DIR}"
    for dir in js css img sounds; do
        [ -L "${ELFINDER_PUBLIC_DIR}/${dir}" ] && rm "${ELFINDER_PUBLIC_DIR}/${dir}"
        [ -d "${ELFINDER_PRIVATE_DIR}/${dir}" ] && ln -sf "${ELFINDER_PRIVATE_DIR}/${dir}" "${ELFINDER_PUBLIC_DIR}/${dir}"
    done
    echo "elfinder dependencies installed successfully."
fi

# configure nginx log
if [ "${ACCESS_LOG:-}" != "1" ]; then
    # disable nginx logging to stdout
    sed -i "s/access_log\ \/dev\/stdout\;/access_log\ \/dev\/null\;/g" /etc/nginx/sites-available/default
    # make nginx error log less verbose
    sed -i "s/error_log\ \/dev\/stdout\ info;/error_log\ \/dev\/stdout\ warn;/g" /etc/nginx/sites-available/default
fi

# DTSW-7779: route /api/ros-config (GET/HEAD only) to the duckietown_duckiedrone
# package's runtime ROS config endpoint. Cross-package coupling, but keeps the
# change local to the dashboard image. If more endpoints appear, generalise to
# /api/<package>/<endpoint> upstream in dt-compose-commons.
if ! grep -q 'location = /api/ros-config' /etc/nginx/sites-available/default; then
    sed -i '/^[[:space:]]*location[[:space:]]*\/[[:space:]]*{$/i \
    location = /api/ros-config {\
        limit_except GET HEAD { deny all; }\
        fastcgi_pass unix:/run/php/php7.4-fpm.sock;\
        fastcgi_param SCRIPT_FILENAME /user-data/packages/duckietown_duckiedrone/modules/renderers/endpoints/ros-config.php;\
        fastcgi_param QUERY_STRING $query_string;\
        include fastcgi_params;\
    }\
' /etc/nginx/sites-available/default
    # Verify the block was successfully inserted
    if ! grep -q 'location = /api/ros-config' /etc/nginx/sites-available/default; then
        echo "ERROR: Failed to insert /api/ros-config nginx location block — nginx config pattern may have changed." >&2
        exit 1
    fi
    # Validate the resulting nginx configuration
    nginx -t || exit 1
fi

NGINX_SITE=/etc/nginx/sites-available/default

# Match "location /path", "location ^~ /path", and "location = /path".
nginx_has_location() {
    local path="$1"
    local escaped="${path//\//\\/}"
    grep -Eq "location[[:space:]]+((=|\\^~)[[:space:]]+)?${escaped}([[:space:]]|\\{)" "${NGINX_SITE}"
}

insert_before_root_location() {
    local block="$1"
    local tmp
    tmp="$(mktemp)"
    printf '%s\n' "${block}" > "${tmp}"
    python3 - "${NGINX_SITE}" "${tmp}" <<'PY'
import sys
conf_path, block_path = sys.argv[1], sys.argv[2]
with open(conf_path, "r", encoding="utf-8") as fh:
    lines = fh.readlines()
block = open(block_path, "r", encoding="utf-8").read()
if not block.endswith("\n"):
    block += "\n"
out = []
inserted = False
for line in lines:
    stripped = line.strip()
    if not inserted and stripped.startswith("location /") and stripped.endswith("{") and stripped[len("location /"):-1].strip() == "":
        out.append(block)
        inserted = True
    out.append(line)
if not inserted:
    sys.exit(2)
with open(conf_path, "w", encoding="utf-8") as fh:
    fh.writelines(out)
PY
    local status=$?
    rm -f "${tmp}"
    if [ "${status}" -ne 0 ]; then
        echo "ERROR: Failed to insert an nginx location before location /." >&2
        exit 1
    fi
}

# Clients already use :9001 (same-origin /rosbridge and ws://host:9001, including
# pages under /dashboard/, which must not be rewritten to /dashboard/rosbridge).
# The filter owns that port. Rosbridge itself listens on 127.0.0.1:9002, which
# is not reachable except through the filter. Autobahn sees Host: 127.0.0.1:9002.
ROS_FILTER="/adapt/rosbridge_guest_filter.py"
ROS_AUTH="${DT_PROJECT_PATH}/assets/rosbridge_auth.php"
ROS_LISTEN_PORT=9001
ROS_UPSTREAM_PORT=9002
if [ ! -f "${ROS_FILTER}" ] || [ ! -f "${ROS_AUTH}" ]; then
    echo "ERROR: rosbridge guest filter assets are missing (${ROS_FILTER})." >&2
    exit 1
fi
export ROSBRIDGE_LISTEN_PORT="${ROS_LISTEN_PORT}"
export ROSBRIDGE_UPSTREAM_PORT="${ROS_UPSTREAM_PORT}"
export ROSBRIDGE_AUTH_SCRIPT="${ROS_AUTH}"
export ROSBRIDGE_AUTH_SOCK=/run/php/php7.4-fpm.sock
python3 "${ROS_FILTER}" &
ros_filter_ready=0
for _ in $(seq 1 50); do
    if (echo >/dev/tcp/127.0.0.1/"${ROS_LISTEN_PORT}") >/dev/null 2>&1; then
        ros_filter_ready=1
        break
    fi
    sleep 0.1
done
if [ "${ros_filter_ready}" != "1" ]; then
    echo "ERROR: rosbridge guest filter did not start on port ${ROS_LISTEN_PORT}. Rosbridge must listen on 127.0.0.1:${ROS_UPSTREAM_PORT} so the filter can take the client port." >&2
    exit 1
fi

if ! nginx_has_location "/rosbridge"; then
    insert_before_root_location "    location = /internal/rosbridge-auth {
        internal;
        include fastcgi_params;
        fastcgi_pass unix:/run/php/php7.4-fpm.sock;
        fastcgi_param SCRIPT_FILENAME ${ROS_AUTH};
    }
    location /rosbridge {
        auth_request /internal/rosbridge-auth;
        auth_request_set \$ros_writer \$upstream_http_x_robot_writer;
        proxy_pass http://127.0.0.1:${ROS_LISTEN_PORT}/;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \"upgrade\";
        proxy_set_header X-Robot-Writer \$ros_writer;
        proxy_set_header Cookie \$http_cookie;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
        proxy_buffering off;
    }"
    if ! nginx_has_location "/rosbridge"; then
        echo "ERROR: Failed to insert /rosbridge nginx location." >&2
        exit 1
    fi
    nginx -t || exit 1
fi

# Shared with /keyboard-controller/ and with write methods on /files/ and /code/.
if ! nginx_has_location "/internal/keyboard-controller-auth"; then
    insert_before_root_location "    location = /internal/keyboard-controller-auth {
        internal;
        include fastcgi_params;
        fastcgi_pass unix:/run/php/php7.4-fpm.sock;
        fastcgi_param SCRIPT_FILENAME /user-data/packages/duckietown_duckiebot/tools/keyboard_controller_auth.php;
    }"
    if ! nginx_has_location "/internal/keyboard-controller-auth"; then
        echo "ERROR: Failed to insert /internal/keyboard-controller-auth nginx location." >&2
        exit 1
    fi
fi

# On :8081 the page origin is the dashboard itself, so these paths never reach
# device-proxy. /health/ and /ros/ stay open: guests read them for Overview and
# Architecture, and port 80 already exposes them. /files/ and /code/ allow GET
# and HEAD without a session; every other method uses the keyboard-controller
# auth subrequest. ^~ keeps /files/*.php on the file service.
insert_device_proxy() {
    local path="$1"
    local upstream="$2"
    local gate="${3:-}"
    if nginx_has_location "${path}"; then
        return 0
    fi
    # auth_request is not valid inside limit_except. GET and HEAD stay on this
    # location with no session. Every other method is internally redirected to a
    # named location that uses the keyboard-controller auth subrequest.
    if [ "${gate}" = "write" ]; then
        local auth_name="${path#/}"
        auth_name="${auth_name%/}_authenticated"
        local upstream_origin="${upstream%/}"
        insert_before_root_location "    location ^~ ${path} {
        proxy_pass ${upstream};
        proxy_set_header Host \$host;
        proxy_read_timeout 60s;
        error_page 418 = @${auth_name};
        if (\$request_method !~ ^(GET|HEAD)\$) {
            return 418;
        }
    }
    location @${auth_name} {
        internal;
        auth_request /internal/keyboard-controller-auth;
        proxy_set_header Host \$host;
        proxy_read_timeout 60s;
        rewrite ^${path}(.*)\$ /\$1 break;
        proxy_pass ${upstream_origin};
    }"
        if ! nginx_has_location "${path}"; then
            echo "ERROR: Failed to insert ${path} nginx location." >&2
            exit 1
        fi
        return 0
    fi
    insert_before_root_location "    location ^~ ${path} {
        proxy_pass ${upstream};
        proxy_set_header Host \$host;
        proxy_read_timeout 60s;
    }"
    if ! nginx_has_location "${path}"; then
        echo "ERROR: Failed to insert ${path} nginx location." >&2
        exit 1
    fi
}
insert_device_proxy "/health/" "http://127.0.0.1:8085/"
insert_device_proxy "/files/" "http://127.0.0.1:8082/" "write"
insert_device_proxy "/code/" "http://127.0.0.1:8086/" "write"
insert_device_proxy "/ros/" "http://127.0.0.1:8084/"
nginx -t || exit 1

# Keyboard controller is published only on the docker bridge. Proxy it on the
# dashboard origin and require a logged-in PHP session.
if ! nginx_has_location "/keyboard-controller/"; then
    # The controller is published on docker0 (see run_keyboard_controller.sh).
    # A host-networked dashboard sees the Wi-Fi router as its default gateway,
    # so that route must not be used as the proxy upstream.
    KC_UPSTREAM_HOST=""
    if ip -4 addr show docker0 >/dev/null 2>&1; then
        KC_UPSTREAM_HOST="$(ip -4 addr show docker0 | awk '/inet /{print $2}' | cut -d/ -f1 | head -1)"
    fi
    KC_UPSTREAM_HOST=${KC_UPSTREAM_HOST:-172.17.0.1}
    insert_before_root_location "    location /keyboard-controller/ {
        auth_request /internal/keyboard-controller-auth;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection \$http_connection;
        rewrite ^/keyboard-controller/(.*)\$ /\$1 break;
        proxy_pass http://${KC_UPSTREAM_HOST}:8090;
    }"
    if ! nginx_has_location "/keyboard-controller/"; then
        echo "ERROR: Failed to insert /keyboard-controller/ nginx location." >&2
        exit 1
    fi
    nginx -t || exit 1
fi

# DTSW-8650: the databases live in the compose-data volume, which outlives image updates, while
# the duckietown_duckiedrone post_update (it installs the default missions) only runs when the
# image is built. When the package version differs from the one last applied to this volume,
# install its default missions here, so updated Duckiedrones get the new default mission. Other
# saved missions are kept, and so is each database's __metadata__.json (its access settings):
# it is only created when missing.
DRONE_PKG_DIR=/user-data/packages/duckietown_duckiedrone
DRONE_MISSIONS_SRC=${DRONE_PKG_DIR}/data/private/default_missions
DRONE_MISSIONS_STAMP=/user-data/databases/.duckietown_duckiedrone_missions_version
if [ -f "${DRONE_PKG_DIR}/VERSION" ] && [ -d "${DRONE_MISSIONS_SRC}" ]; then
    DRONE_PKG_VERSION=$(cat "${DRONE_PKG_DIR}/VERSION")
    if [ "$(cat "${DRONE_MISSIONS_STAMP}" 2>/dev/null)" != "${DRONE_PKG_VERSION}" ]; then
        echo "Installing the default missions of duckietown_duckiedrone v${DRONE_PKG_VERSION}..."
        missions_ok=1
        for src_db in "${DRONE_MISSIONS_SRC}"/*/; do
            db=/user-data/databases/data/$(basename "${src_db}")
            mkdir -p "${db}" || missions_ok=0
            for src in "${src_db}"*; do
                name=$(basename "${src}")
                if [ "${name}" = "__metadata__.json" ] && [ -e "${db}/${name}" ]; then
                    continue
                fi
                cp "${src}" "${db}/${name}" || missions_ok=0
            done
        done
        if [ "${missions_ok}" = "1" ]; then
            echo "${DRONE_PKG_VERSION}" > "${DRONE_MISSIONS_STAMP}"
        else
            echo "WARNING: Could not install the default missions of duckietown_duckiedrone." >&2
        fi
    fi
fi

# make sure all databases belong to ${DT_USER_NAME}
if [ -d /user-data/databases ]; then
    :
fi

# ----------------------------------------------------------------------------
# YOUR CODE ABOVE THIS LINE

# run compose entrypoint (https://github.com/duckietown/compose/blob/stable/assets/entrypoint.sh)
php-fpm7.4 -F &
exec nginx -g 'daemon off;'

# wait for app to end
dt-launchfile-join
