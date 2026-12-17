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
LOG_FILE="$LOG_DIR/bootstrap-$(date +%Y%m%d-%H%M%S).log"

install -d -m 0750 "$LOG_DIR"
touch "$LOG_FILE"
chmod 0640 "$LOG_FILE"

exec > >(tee -a "$LOG_FILE") 2>&1

trap 'echo "ERROR: Bootstrap failed at line $LINENO." >&2' ERR

echo "=== PICARO HOUSE SERVER BOOTSTRAP ==="
echo "Started: $(date -Is)"
echo "Hostname: $(hostname)"

# Validate operating system.
echo "=== VALIDATING OPERATING SYSTEM ==="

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

# Require an explicit storage choice before making changes.
MEDIA_PATH=/mnt/media
if ! mountpoint -q "$MEDIA_PATH" && [[ "${ALLOW_ROOT_MEDIA:-0}" != 1 ]]; then
    echo "Mount storage at $MEDIA_PATH first, or explicitly set ALLOW_ROOT_MEDIA=1 for root-disk storage."
    exit 1
fi
APP_USER="${SUDO_USER:-}"
if [[ -z "$APP_USER" || "$APP_USER" == root ]]; then
    echo "Run sudo from the intended non-root application user."
    exit 1
fi
PUID="$(id -u "$APP_USER")"
PGID="$(id -g "$APP_USER")"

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

# Disable unused installation media repository.
echo "=== CONFIGURING APT SOURCES ==="

if [[ -f /etc/apt/sources.list.d/cdrom.sources ]]; then
    mv /etc/apt/sources.list.d/cdrom.sources \
       /etc/apt/sources.list.d/cdrom.sources.disabled

    echo "Installation media repository disabled."
else
    echo "No installation media repository found."
fi

# Prevent automatic reboots during package updates.
echo "=== CONFIGURING REBOOT POLICY ==="

UPDATE_CONFIG="/etc/apt/apt.conf.d/99-picaro-house-updates"

cat > "$UPDATE_CONFIG" <<'EOF'
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Automatic-Reboot-WithUsers "false";
EOF

chmod 0644 "$UPDATE_CONFIG"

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
    echo "ERROR: Chrony must be enabled, active and synchronized within 5 seconds." >&2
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
new_dir /docker root root
for path in arcane arcane/data arcane/projects bookorbit bookorbit/app jellyfin jellyfin/library lidarr lidarr/library prowlarr prowlarr/config qbittorrent qbittorrent/config radarr radarr/library romarr slskd sonarr sonarr/config syncthing; do
    new_dir "/docker/$path" "$PUID" "$PGID"
done
# Image-managed data (including databases): leave initialization to the image.
for path in beszel beszel/data beszel/socket beszel/agent_data bookorbit/postgres gluetun romm romm/config romm/resources romm/assets romm/database romm-sync-bridge seerr seerr/config traefik traefik/certs traefik/logs zerobyte; do
    new_dir "/docker/$path" root root
done
new_dir "$MEDIA_PATH" "$PUID" "$PGID"
for path in books movies music tv tvshows roms downloads downloads/movies downloads/tvshows downloads/music downloads/incomplete downloads/incomplete/slskd backups; do
    new_dir "$MEDIA_PATH/$path" "$PUID" "$PGID"
done
for path in /docker/arcane/projects /docker/slskd "$MEDIA_PATH/downloads/music" "$MEDIA_PATH/downloads/incomplete/slskd"; do
    if ! sudo -u "$APP_USER" test -w "$path"; then
        echo "Existing directory is not writable by $APP_USER: $path" >&2
        exit 1
    fi
done

# Configure unattended security updates.
echo "=== CONFIGURING UNATTENDED SECURITY UPDATES ==="

cat > "$UPDATE_CONFIG" <<'EOF'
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

chmod 0644 "$UPDATE_CONFIG"

echo "Unattended security update policy configured."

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
        -f='${Status}' "$package" 2>/dev/null |
        grep -qx "install ok installed"; then

        echo "ERROR: Conflicting package detected: $package"
        echo "Remove the conflicting package before continuing."
        exit 1
    fi
done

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

DOCKER_CONFIG_DIR="/etc/docker"
DOCKER_CONFIG="$DOCKER_CONFIG_DIR/daemon.json"

install -d -m 0755 "$DOCKER_CONFIG_DIR"

TEMP_CONFIG="$(mktemp "$DOCKER_CONFIG_DIR/daemon.json.XXXXXX")"
TEST_CONTAINER=""

# Clean up temporary files and verification containers.
cleanup() {
    if [[ -n "${TEMP_CONFIG:-}" ]]; then
        rm -f "$TEMP_CONFIG"
    fi

    if [[ -n "${TEST_CONTAINER:-}" ]]; then
        docker rm -f "$TEST_CONTAINER" >/dev/null 2>&1 || true
    fi
}

trap cleanup EXIT

if [[ -f "$DOCKER_CONFIG" ]]; then
    jq '
        .["log-driver"] = "json-file" |
        .["log-opts"] = (
            (.["log-opts"] // {}) + {
                "max-size": "10m",
                "max-file": "3"
            }
        )
    ' "$DOCKER_CONFIG" > "$TEMP_CONFIG"
else
    cat > "$TEMP_CONFIG" <<'EOF'
{
    "log-driver": "json-file",
    "log-opts": {
        "max-size": "10m",
        "max-file": "3"
    }
}
EOF
fi

# Validate Docker configuration before applying it.
dockerd --validate --config-file="$TEMP_CONFIG"

DOCKER_CONFIG_CHANGED=false

if [[ ! -f "$DOCKER_CONFIG" ]] ||
   ! cmp -s "$TEMP_CONFIG" "$DOCKER_CONFIG"; then

    if [[ -f "$DOCKER_CONFIG" ]]; then
        cp -a "$DOCKER_CONFIG" \
            "$DOCKER_CONFIG.backup-$(date +%Y%m%d-%H%M%S)"
    fi

    install -m 0644 "$TEMP_CONFIG" "$DOCKER_CONFIG"

    DOCKER_CONFIG_CHANGED=true

    echo "Docker log rotation configured."
else
    echo "Docker log rotation already configured."
fi

rm -f "$TEMP_CONFIG"
TEMP_CONFIG=""

# Enable and start Docker services.
echo "=== CONFIGURING DOCKER SERVICE ==="

systemctl enable --now containerd.service
systemctl enable --now docker.service

if [[ "$DOCKER_CONFIG_CHANGED" == "true" ]]; then
    systemctl restart docker.service
fi

# Shared network and remote access.
if ! docker network inspect proxynet >/dev/null 2>&1; then
    docker network create proxynet
fi
[[ "$(docker network inspect --format '{{.Driver}}' proxynet)" == bridge ]]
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

cat "$DOCKER_CONFIG"

# Test Docker container execution.
echo "=== TESTING DOCKER CONTAINER ==="

docker run --rm hello-world

# Verify effective container log rotation.
echo "=== VERIFYING EFFECTIVE LOG ROTATION ==="

TEST_CONTAINER="$(docker create hello-world)"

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

# Verify effective APT configuration.
echo "=== VERIFYING SECURITY UPDATE POLICY ==="

APT_CONFIG="$(apt-config dump)"

for setting in \
    'APT::Periodic::Enable "1";' \
    'APT::Periodic::Update-Package-Lists "1";' \
    'APT::Periodic::Unattended-Upgrade "1";' \
    'Unattended-Upgrade::Automatic-Reboot "false";' \
    'Unattended-Upgrade::Automatic-Reboot-WithUsers "false";'
do
    if ! grep -Fxq "$setting" <<< "$APT_CONFIG"; then
        echo "ERROR: Expected APT setting not found:"
        echo "$setting"
        exit 1
    fi

    echo "Verified: $setting"
done

echo "=== ALLOWED SECURITY UPDATE ORIGINS ==="

grep -E 'Unattended-Upgrade::(Allowed-Origins|Origins-Pattern)' \
    <<< "$APT_CONFIG"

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
