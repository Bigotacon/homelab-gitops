#!/usr/bin/env bash

set -Eeuo pipefail

# Require administrator privileges.
if [[ "$EUID" -ne 0 ]]; then
    echo "Please run with sudo."
    exit 1
fi

# Prevent concurrent bootstrap executions.
LOCK_FILE="/run/lock/picaro-house-bootstrap.lock"

exec 9>"$LOCK_FILE"

if ! flock -n 9; then
    echo "ERROR: Another bootstrap instance is already running." >&2
    echo "Wait for the existing installation to complete." >&2
    exit 1
fi

# Configure execution logging.
LOG_DIR="/var/log/picaro-house"
install -d -m 0750 "$LOG_DIR"
LOG_FILE="$(mktemp "$LOG_DIR/bootstrap-$(date +%Y%m%d-%H%M%S)-XXXXXX.log")"

exec > >(tee -a "$LOG_FILE") 2>&1

trap 'echo "ERROR: Bootstrap failed at line $LINENO." >&2' ERR

echo "=== PICARO HOUSE SERVER BOOTSTRAP ==="
echo "Started: $(date -Is)"
echo "Hostname: $(hostname)"

# Validate operating system.
echo "=== VALIDATING OPERATING SYSTEM ==="

# shellcheck source=/dev/null
source /etc/os-release

if [[ "$ID" != "ubuntu" || "$VERSION_ID" != "26.04" ]]; then
    echo "Ubuntu 26.04 LTS is required."
    exit 1
fi

echo "Supported operating system: $PRETTY_NAME"

# Validate architecture.
echo "=== VALIDATING ARCHITECTURE ==="

ARCHITECTURE="$(dpkg --print-architecture)"

case "$ARCHITECTURE" in
    amd64|arm64)
        echo "Supported architecture: $ARCHITECTURE"
        ;;
    *)
        echo "Unsupported architecture: $ARCHITECTURE"
        exit 1
        ;;
esac

# Identify application owner.
APP_USER="${SUDO_USER:-}"
if [[ -z "$APP_USER" || "$APP_USER" == root ]]; then
    echo "Run sudo from the intended non-root application user."
    exit 1
fi
PUID="$(id -u "$APP_USER")"
PGID="$(id -g "$APP_USER")"
if [[ "$PUID" == 0 || "$PGID" == 0 ]]; then
    echo "Choose a non-root application account and group." >&2
    exit 1
fi
readonly DOCKER_BASE_PATH=/docker
readonly TEST_IMAGE="hello-world:linux@sha256:5e22040d441e5fb3aed38368acbe8486b575d7018df38dbdfbc7311fbb2ef3a9"

# Configure noninteractive package installation.
export DEBIAN_FRONTEND=noninteractive

APT_OPTIONS=(
    -o DPkg::Lock::Timeout=300
    -o Acquire::Retries=3
    -o Dpkg::Options::=--force-confdef
    -o Dpkg::Options::=--force-confold
)

# Refresh package lists with retry protection.
apt_update_with_retry() {
    local max_attempts=3
    local retry_delay=60
    local attempt

    for ((attempt=1; attempt<=max_attempts; attempt++)); do
        echo "APT update attempt $attempt of $max_attempts"

        if apt-get \
            "${APT_OPTIONS[@]}" \
            -o APT::Update::Error-Mode=any \
            update; then

            echo "APT package lists updated successfully."
            return 0
        fi

        if (( attempt < max_attempts )); then
            echo "WARNING: APT update failed."
            echo "Retrying in $retry_delay seconds..."
            sleep "$retry_delay"
        fi
    done

    echo "ERROR: APT update failed after $max_attempts attempts." >&2
    return 1
}

# Check for conflicting Docker packages.
echo "=== CHECKING DOCKER PREREQUISITES ==="

CONFLICTING_PACKAGES=(
    docker.io
    docker-compose
    docker-compose-v2
    docker-doc
    podman-docker
    containerd
    runc
)

for package in "${CONFLICTING_PACKAGES[@]}"; do
    if dpkg-query -W \
        -f="\${Status}" "$package" 2>/dev/null |
        grep -qx "install ok installed"; then

        echo "ERROR: Conflicting package detected: $package"
        echo "Remove the conflicting package before continuing."
        exit 1
    fi
done

# Disable unused installation media repository.
echo "=== CONFIGURING APT SOURCES ==="

if [[ -f /etc/apt/sources.list.d/cdrom.sources ]]; then
    mv /etc/apt/sources.list.d/cdrom.sources \
       /etc/apt/sources.list.d/cdrom.sources.disabled

    echo "Installation media repository disabled."
else
    echo "No installation media repository found."
fi

# Install system and security updates.
echo "=== UPDATING OPERATING SYSTEM ==="

apt_update_with_retry

apt-get "${APT_OPTIONS[@]}" upgrade -y

# Install essential dependencies.
echo "=== INSTALLING DEPENDENCIES ==="

apt-get "${APT_OPTIONS[@]}" install -y \
    git \
    curl \
    wget \
    ca-certificates \
    jq \
    unzip \
    chrony \
    htop \
    rclone \
    openssl \
    unattended-upgrades \
    update-notifier-common

# Verify dependencies.
echo "=== VERIFYING DEPENDENCIES ==="

for command in \
    git \
    curl \
    wget \
    jq \
    unzip \
    htop \
    rclone \
    openssl \
    chronyc \
    setpriv \
    unattended-upgrade
do
    command -v "$command"
done

# Check time before provisioning services.
echo "=== VERIFYING TIME SYNCHRONIZATION ==="
systemctl enable --now chrony.service
if ! systemctl is-enabled --quiet chrony.service ||
   ! systemctl is-active --quiet chrony.service ||
   ! chronyc waitsync 30 4.99 0 2; then
    echo "ERROR: Chrony could not synchronize with less than 5 seconds of remaining correction." >&2
    echo "Check chronyc tracking and chronyc sources -v, then rerun bootstrap." >&2
    exit 1
fi

# Prepare infrastructure for OneDrive backups without external storage.
echo "=== PREPARING BACKUP INFRASTRUCTURE ==="

for directory in \
    /var/lib/picaro-house/rclone \
    /var/backups/picaro-house/system \
    /var/backups/picaro-house/restore
do
    if [[ -L "$directory" ]]; then
        echo "ERROR: Backup directory must not be a symlink: $directory" >&2
        exit 1
    fi
    if [[ ! -d "$directory" ]]; then
        install -d -o root -g root -m 0700 "$directory"
    fi
    [[ "$(stat -c '%u:%g:%a' "$directory")" == "0:0:700" ]]
done

rclone version

# Provision only missing directories; never recursively change existing data.
new_dir() {
    local path="$1" owner="$2" group="$3"
    if [[ -L "$path" ]]; then
        echo "Refusing symlink: $path" >&2
        return 1
    fi
    if [[ ! -d "$path" ]]; then
        install -d -m 0750 -o "$owner" -g "$group" "$path"
    fi
}
if [[ ! -d "$DOCKER_BASE_PATH" ]]; then
    install -d -m 0755 -o root -g root "$DOCKER_BASE_PATH"
fi
[[ ! -L "$DOCKER_BASE_PATH" ]]
sudo -u "$APP_USER" test -x "$DOCKER_BASE_PATH" || { echo 'Application user cannot traverse /docker'; exit 1; }

for path in arcane arcane/data arcane/projects aurral aurral/config bookorbit bookorbit/app \
    jellyfin jellyfin/library lidarr lidarr/library metube metube/state paperless-ngx paperless-ngx/data \
    paperless-ngx/media paperless-ngx/consume paperless-ngx/export prowlarr prowlarr/config \
    qbittorrent qbittorrent/config radarr radarr/library romarr slskd sonarr sonarr/config \
    soularr syncthing uptime-kuma; do
    new_dir "$DOCKER_BASE_PATH/$path" "$PUID" "$PGID"
done

# Image-managed data (including databases): leave initialization to the image.
for path in adguard-home adguard-home/conf adguard-home/work beszel beszel/data beszel/socket \
    beszel/agent_data bookorbit/postgres dbackup gluetun romm romm/config romm/resources romm/assets \
    romm/database romm-sync-bridge traefik traefik/certs traefik/logs zerobyte; do
    new_dir "$DOCKER_BASE_PATH/$path" root root
done

# The official Seerr image runs as node, independently of the host account.
new_dir "$DOCKER_BASE_PATH/seerr" 1000 1000
new_dir "$DOCKER_BASE_PATH/seerr/config" 1000 1000
for access in -r -w -x; do
    if ! setpriv --reuid=1000 --regid=1000 --clear-groups test "$access" "$DOCKER_BASE_PATH/seerr/config"; then
        echo "ERROR: Check seerr and seerr/config access for 1000:1000. Existing ownership was preserved." >&2
        exit 1
    fi
done

for path in arcane/data arcane/projects aurral/config metube/state paperless-ngx/data paperless-ngx/media \
    paperless-ngx/consume paperless-ngx/export slskd soularr uptime-kuma; do
    if ! sudo -u "$APP_USER" test -w "$DOCKER_BASE_PATH/$path" ||
       ! sudo -u "$APP_USER" test -x "$DOCKER_BASE_PATH/$path"; then
        echo "Existing directory is not writable or traversable by $APP_USER: $DOCKER_BASE_PATH/$path" >&2
        exit 1
    fi
done

# Optional host-only diagnostic. Do not require a GPU on development or ARM hosts.
intel_render_found=false
for device in /dev/dri/renderD*; do
    [[ -c "$device" ]] || continue
    vendor="/sys/class/drm/${device##*/}/device/vendor"
    if [[ -r "$vendor" && "$(<"$vendor")" == 0x8086 ]]; then
        echo "Intel render node: $device (GID $(stat -c %g "$device")). Verify Jellyfin access separately."
        intel_render_found=true
    fi
done
if [[ "$intel_render_found" == false ]]; then
    echo "WARNING: No Intel render node found. Check the iGPU and driver before enabling Quick Sync."
fi

# Configure the official Docker repository.
echo "=== CONFIGURING DOCKER REPOSITORY ==="

install -m 0755 -d /etc/apt/keyrings

curl -fsSL \
    --retry 3 \
    https://download.docker.com/linux/ubuntu/gpg \
    -o /etc/apt/keyrings/docker.asc

chmod a+r /etc/apt/keyrings/docker.asc

cat > /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${UBUNTU_CODENAME:-$VERSION_CODENAME}
Components: stable
Architectures: $ARCHITECTURE
Signed-By: /etc/apt/keyrings/docker.asc
EOF

# Install Docker Engine and plugins.
echo "=== INSTALLING DOCKER ==="

apt_update_with_retry

apt-get "${APT_OPTIONS[@]}" install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

# Configure Docker log rotation.
echo "=== CONFIGURING DOCKER LOG ROTATION ==="

DAEMON_CONFIG=/etc/docker/daemon.json
install -d -m 0755 /etc/docker
if [[ -L "$DAEMON_CONFIG" || ( -e "$DAEMON_CONFIG" && ! -f "$DAEMON_CONFIG" ) ]]; then
    echo "ERROR: Expected a regular Docker configuration file." >&2
    exit 1
fi

TEMP_CONFIG=""
TEMP_POLICY=""
TEST_CONTAINER=""
cleanup() {
    if [[ -n "$TEMP_CONFIG" ]]; then rm -f -- "$TEMP_CONFIG"; fi
    if [[ -n "$TEMP_POLICY" ]]; then rm -f -- "$TEMP_POLICY"; fi
    if [[ -n "$TEST_CONTAINER" ]]; then
        docker rm -f "$TEST_CONTAINER" >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

# Preserve unrelated keys. Never print the daemon configuration or proxy credentials.
TEMP_CONFIG="$(mktemp /etc/docker/.daemon.json.XXXXXX)"
if [[ -f "$DAEMON_CONFIG" ]]; then
    if ! jq -se 'length == 1 and (.[0] | type == "object") and
        (.[0]["log-opts"] | . == null or type == "object")' "$DAEMON_CONFIG" >/dev/null 2>&1; then
        echo "ERROR: Check daemon.json and log-opts locally. No changes made to this file." >&2
        exit 1
    fi
    jq '.["log-driver"] = "json-file" |
        .["log-opts"] += {"max-size": "10m", "max-file": "3"}' \
        "$DAEMON_CONFIG" > "$TEMP_CONFIG"
else
    printf '%s\n' '{"log-driver":"json-file","log-opts":{"max-size":"10m","max-file":"3"}}' > "$TEMP_CONFIG"
fi
if ! dockerd --validate --config-file="$TEMP_CONFIG" >/dev/null 2>&1; then
    echo "ERROR: Docker rejected the proposed configuration. Review daemon.json locally." >&2
    exit 1
fi

systemctl enable --now containerd.service
systemctl enable docker.service
if [[ -f "$DAEMON_CONFIG" ]] && jq -se '.[0] == .[1]' "$DAEMON_CONFIG" "$TEMP_CONFIG" >/dev/null; then
    echo "Docker log rotation already configured."
    systemctl start docker.service
else
    backup=""
    if [[ -f "$DAEMON_CONFIG" ]]; then
        backup="$(mktemp /etc/docker/daemon.json.backup-XXXXXX)"
        cp -- "$DAEMON_CONFIG" "$backup"
    fi
    mv -f -- "$TEMP_CONFIG" "$DAEMON_CONFIG"
    TEMP_CONFIG=""
    if ! systemctl restart docker.service; then
        echo "ERROR: Docker restart failed. Restoring the previous configuration." >&2
        if [[ -n "$backup" ]]; then
            mv -f -- "$backup" "$DAEMON_CONFIG"
        else
            rm -f -- "$DAEMON_CONFIG"
        fi
        systemctl start docker.service || echo "ERROR: Docker still needs attention." >&2
        exit 1
    fi
    echo "Docker log rotation configured."
fi

# Shared network and remote access.
if ! docker network inspect proxynet >/dev/null 2>&1; then
    docker network create proxynet
fi
[[ "$(docker network inspect --format '{{.Driver}}' proxynet)" == bridge ]]
# Only database servers and DBackup join this private network.
if ! docker network inspect backupnet >/dev/null 2>&1; then
    docker network create --internal backupnet
fi
[[ "$(docker network inspect --format '{{.Driver}} {{.Internal}}' backupnet)" == 'bridge true' ]]
if ! command -v tailscale >/dev/null; then
    curl -fsSL --retry 3 "https://pkgs.tailscale.com/stable/ubuntu/${VERSION_CODENAME}.noarmor.gpg" -o /usr/share/keyrings/tailscale-archive-keyring.gpg
    curl -fsSL --retry 3 "https://pkgs.tailscale.com/stable/ubuntu/${VERSION_CODENAME}.tailscale-keyring.list" -o /etc/apt/sources.list.d/tailscale.list
    apt_update_with_retry
    apt-get "${APT_OPTIONS[@]}" install -y tailscale
fi
systemctl enable --now tailscaled.service
echo "Authenticate separately with sudo tailscale up."
echo "Set application PUID=$PUID and PGID=$PGID in environment files."

# Verify Docker installation.
echo "=== VERIFYING DOCKER ==="

docker version
docker compose version
docker buildx version

# Verify Docker services.
echo "=== VERIFYING DOCKER SERVICE ==="

systemctl is-active docker.service
systemctl is-enabled docker.service

systemctl is-active containerd.service
systemctl is-enabled containerd.service

# Verify Docker logging configuration.
echo "=== VERIFYING DOCKER LOGGING ==="

LOGGING_DRIVER="$(docker info --format '{{.LoggingDriver}}')"

echo "Logging driver: $LOGGING_DRIVER"

if [[ "$LOGGING_DRIVER" != "json-file" ]]; then
    echo "ERROR: Unexpected Docker logging driver."
    exit 1
fi

# Test Docker container execution.
echo "=== TESTING DOCKER CONTAINER ==="

docker run --rm "$TEST_IMAGE"

# Verify effective container log rotation.
echo "=== VERIFYING EFFECTIVE LOG ROTATION ==="

TEST_CONTAINER="$(docker create "$TEST_IMAGE")"

docker inspect \
    --format '{{json .HostConfig.LogConfig}}' \
    "$TEST_CONTAINER" |
    jq -e '
        .Type == "json-file" and
        .Config["max-size"] == "10m" and
        .Config["max-file"] == "3"
    '

docker rm "$TEST_CONTAINER" >/dev/null
TEST_CONTAINER=""

echo "Container log rotation verified."

# Stage the complete policy after the installation checks. A failed rerun must
# never leave a partial policy in apt.conf.d.
UPDATE_CONFIG=/etc/apt/apt.conf.d/99-picaro-house-updates
if [[ -L "$UPDATE_CONFIG" || ( -e "$UPDATE_CONFIG" && ! -f "$UPDATE_CONFIG" ) ]]; then
    echo "ERROR: Expected a regular APT policy file." >&2
    exit 1
fi
TEMP_POLICY="$(mktemp /etc/apt/apt.conf.d/.picaro-updates.XXXXXX)"
cat > "$TEMP_POLICY" <<'EOF'
// Picaro House automatic security update policy.

APT::Periodic::Enable "1";
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";

#clear Unattended-Upgrade::Allowed-Origins;
#clear Unattended-Upgrade::Origins-Pattern;

Unattended-Upgrade::Allowed-Origins {
    "${distro_id}:${distro_codename}-security";
    "${distro_id}ESMApps:${distro_codename}-apps-security";
    "${distro_id}ESM:${distro_codename}-infra-security";
};

Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Automatic-Reboot-WithUsers "false";
EOF

validate_policy() {
    local settings="$1" setting
    for setting in \
        'APT::Periodic::Enable "1";' \
        'APT::Periodic::Update-Package-Lists "1";' \
        'APT::Periodic::Unattended-Upgrade "1";' \
        'Unattended-Upgrade::Automatic-Reboot "false";' \
        'Unattended-Upgrade::Automatic-Reboot-WithUsers "false";'
    do
        if ! grep -Fxq "$setting" <<< "$settings"; then
            echo "ERROR: Missing required APT setting: $setting" >&2
            return 1
        fi
    done
    if ! grep -Fqx "Unattended-Upgrade::Allowed-Origins:: \"\${distro_id}:\${distro_codename}-security\";" <<< "$settings"; then
        echo "ERROR: Ubuntu security origin is missing from APT policy." >&2
        return 1
    fi
}

candidate="$(apt-config -c "$TEMP_POLICY" dump)"
validate_policy "$candidate"

# Install by same-directory rename. Restore the previous policy on a conflicting override.
if ! cmp -s "$TEMP_POLICY" "$UPDATE_CONFIG"; then
    previous_policy=""
    if [[ -f "$UPDATE_CONFIG" ]]; then
        previous_policy="$(mktemp /etc/apt/apt.conf.d/.picaro-previous.XXXXXX)"
        cp -a -- "$UPDATE_CONFIG" "$previous_policy"
    fi
    chmod 0644 "$TEMP_POLICY"
    mv -f -- "$TEMP_POLICY" "$UPDATE_CONFIG"
    TEMP_POLICY=""
    if ! effective="$(apt-config dump)" || ! validate_policy "$effective"; then
        if [[ -n "$previous_policy" ]]; then
            mv -f -- "$previous_policy" "$UPDATE_CONFIG"
        else
            rm -f -- "$UPDATE_CONFIG"
        fi
        echo "ERROR: Could not verify effective APT policy. Previous state restored." >&2
        exit 1
    fi
    if [[ -n "$previous_policy" ]]; then rm -f -- "$previous_policy"; fi
else
    effective="$(apt-config dump)"
    validate_policy "$effective"
fi
echo "Unattended security update policy verified."

# Enable automatic update timers.
echo "=== ENABLING AUTOMATIC SECURITY UPDATES ==="

systemctl enable --now apt-daily.timer
systemctl enable --now apt-daily-upgrade.timer

# Verify automatic update configuration.
echo "=== VERIFYING AUTOMATIC UPDATE TIMERS ==="

systemctl is-active apt-daily.timer
systemctl is-enabled apt-daily.timer

systemctl is-active apt-daily-upgrade.timer
systemctl is-enabled apt-daily-upgrade.timer

systemctl list-timers \
    apt-daily.timer \
    apt-daily-upgrade.timer \
    --no-pager

# Report remaining available updates.
echo "=== CHECKING REMAINING SYSTEM UPDATES ==="

apt list --upgradable

# Check whether a manual reboot is necessary.
echo "=== CHECKING REBOOT REQUIREMENT ==="

if [[ -f /var/run/reboot-required ]]; then
    echo "WARNING: A system reboot is required."

    if [[ -f /var/run/reboot-required.pkgs ]]; then
        echo "Packages requesting reboot:"
        cat /var/run/reboot-required.pkgs
    fi

    echo "Automatic reboot is disabled."
    echo "Run sudo reboot when ready."
else
    echo "No reboot required."
fi

echo "=== BOOTSTRAP COMPLETE ==="
echo "Finished: $(date -Is)"
echo "Log file: $LOG_FILE"
