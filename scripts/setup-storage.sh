#!/usr/bin/env bash

set -Eeuo pipefail

# Require administrator privileges.
if [[ "$EUID" -ne 0 ]]; then
    echo "Please run with sudo."
    exit 1
fi

# Prevent concurrent executions.
LOCK_FILE="/run/lock/picaro-house-storage.lock"

exec 9>"$LOCK_FILE"

if ! flock -n 9; then
    echo "ERROR: Another storage setup is already running."
    exit 1
fi

# Configure execution logging.
LOG_DIR="/var/log/picaro-house"
LOG_FILE="$LOG_DIR/storage-$(date +%Y%m%d-%H%M%S).log"

install -d -m 0750 "$LOG_DIR"
touch "$LOG_FILE"
chmod 0640 "$LOG_FILE"

exec > >(tee -a "$LOG_FILE") 2>&1

trap 'echo "ERROR: Storage setup failed at line $LINENO."' ERR

echo "=== PICARO HOUSE STORAGE SETUP ==="
echo "Started: $(date -Is)"
echo "Hostname: $(hostname)"

# Storage configuration.
MOUNT_POINT="/mnt/media"
FSTAB_FILE="/etc/fstab"

MEDIA_DIRECTORIES=(
    books
    downloads
    movies
    music
    roms
    tvshows
    tv
    backups
    downloads/movies
    downloads/tvshows
    downloads/music
    downloads/incomplete
    downloads/incomplete/slskd
    sync
    sync/saves
    sync/states
)

# Identify the application user.
echo "=== IDENTIFYING STORAGE USER ==="

STORAGE_USER="${SUDO_USER:-}"

if [[ -z "$STORAGE_USER" || "$STORAGE_USER" == "root" ]]; then
    echo "ERROR: Run this script using sudo from a regular user."
    exit 1
fi

USER_ID="$(id -u "$STORAGE_USER")"
GROUP_ID="$(id -g "$STORAGE_USER")"

echo "User: $STORAGE_USER"
echo "UID: $USER_ID"
echo "GID: $GROUP_ID"

# Verify required commands.
echo "=== VERIFYING DEPENDENCIES ==="

for cmd in lsblk blkid findmnt jq mount mountpoint flock runuser udevadm; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: Required command not found: $cmd"
        echo "Run bootstrap.sh before configuring storage."
        exit 1
    fi
done

# Allow recently connected USB devices to initialize.
udevadm settle

# Detect external USB storage.
echo "=== DETECTING EXTERNAL STORAGE ==="

DEVICE_INFO="$(lsblk --json --tree \
    -o PATH,NAME,TYPE,TRAN,SIZE,FSTYPE,UUID,MOUNTPOINTS)"

mapfile -t USB_DISKS < <(
    jq -r '
        .blockdevices[]
        | select(.type == "disk" and .tran == "usb")
        | .path
    ' <<< "$DEVICE_INFO"
)

if [[ "${#USB_DISKS[@]}" -eq 0 ]]; then
    echo "ERROR: No external USB storage device detected."
    echo "Connect an external storage device and try again."
    exit 1
fi

if [[ "${#USB_DISKS[@]}" -gt 1 ]]; then
    echo "ERROR: Multiple USB storage devices detected."
    printf '%s\n' "${USB_DISKS[@]}"
    echo "Disconnect additional storage devices and try again."
    exit 1
fi

USB_DISK="${USB_DISKS[0]}"

echo "Detected USB disk: $USB_DISK"

lsblk -o NAME,SIZE,TYPE,TRAN,FSTYPE,LABEL,UUID,MOUNTPOINTS "$USB_DISK"

# Prevent accidental modification of active system storage
# or devices mounted for another purpose.
echo "=== VALIDATING EXTERNAL DEVICE ==="

USB_INFO="$(lsblk --json --tree \
    -o PATH,TYPE,FSTYPE,UUID,MOUNTPOINTS "$USB_DISK")"

OTHER_MOUNTS="$(
    jq -r --arg target "$MOUNT_POINT" '
        .. | objects
        | .mountpoints? // []
        | .[]
        | select(. != null and . != "" and . != $target)
    ' <<< "$USB_INFO"
)"

if [[ -n "$OTHER_MOUNTS" ]]; then
    echo "ERROR: External storage is already mounted elsewhere:"
    echo "$OTHER_MOUNTS"
    exit 1
fi

# Identify a supported filesystem.
mapfile -t PARTITIONS < <(
    jq -r '
        .. | objects
        | select(.type == "part" or .type == "disk")
        | select(
            .fstype == "ntfs" or
            .fstype == "exfat" or
            .fstype == "ext4"
        )
        | select(.uuid != null and .uuid != "")
        | .path
    ' <<< "$USB_INFO"
)

if [[ "${#PARTITIONS[@]}" -eq 0 ]]; then
    echo "ERROR: No supported filesystem detected."
    echo "Supported filesystems: NTFS, exFAT and ext4."
    echo "Prepare the drive on your local computer first."
    exit 1
fi

if [[ "${#PARTITIONS[@]}" -gt 1 ]]; then
    echo "ERROR: Multiple supported filesystems detected."
    printf '%s\n' "${PARTITIONS[@]}"
    echo "Unable to determine which filesystem to mount safely."
    exit 1
fi

DEVICE="${PARTITIONS[0]}"

FILESYSTEM="$(blkid -s TYPE -o value "$DEVICE")"
UUID="$(blkid -s UUID -o value "$DEVICE")"

if [[ ! "$UUID" =~ ^[[:xdigit:]-]+$ ]]; then
    echo "ERROR: Invalid or unsupported filesystem UUID."
    exit 1
fi

# Verify that the UUID uniquely identifies the selected device.
mapfile -t UUID_DEVICES < <(
    blkid -c /dev/null -t "UUID=$UUID" -o device
)

if [[ "${#UUID_DEVICES[@]}" -ne 1 ||
      "${UUID_DEVICES[0]:-}" != "$DEVICE" ]]; then
    echo "ERROR: Filesystem UUID does not uniquely identify the USB device."
    exit 1
fi

echo "=== STORAGE INFORMATION ==="
echo "Device: $DEVICE"
echo "Filesystem: $FILESYSTEM"
echo "UUID: $UUID"
echo "Mount point: $MOUNT_POINT"

# Configure filesystem-specific mount options.
echo "=== CONFIGURING MOUNT OPTIONS ==="

case "$FILESYSTEM" in
    ntfs)
        MOUNT_TYPE="ntfs3"
        MOUNT_OPTIONS="rw,nosuid,nodev,noexec,uid=$USER_ID,gid=$GROUP_ID,dmask=0022,fmask=0133"
        FSCK_PASS=0
        ;;

    exfat)
        MOUNT_TYPE="exfat"
        MOUNT_OPTIONS="rw,nosuid,nodev,noexec,uid=$USER_ID,gid=$GROUP_ID,dmask=0022,fmask=0133"
        FSCK_PASS=0
        ;;

    ext4)
        MOUNT_TYPE="ext4"
        MOUNT_OPTIONS="rw,nosuid,nodev,noexec"
        FSCK_PASS=2
        ;;

    *)
        echo "ERROR: Unsupported filesystem: $FILESYSTEM"
        exit 1
        ;;
esac

FSTAB_OPTIONS="$MOUNT_OPTIONS,nofail,x-systemd.device-timeout=10s"

FSTAB_ENTRY="UUID=$UUID $MOUNT_POINT $MOUNT_TYPE $FSTAB_OPTIONS 0 $FSCK_PASS"

# Check for conflicting persistent mount entries.
echo "=== CHECKING EXISTING STORAGE CONFIGURATION ==="

EXISTING_ENTRY="$(
    awk -v target="$MOUNT_POINT" '
        $1 !~ /^#/ && $2 == target {
            print
        }
    ' "$FSTAB_FILE"
)"

if [[ -n "$EXISTING_ENTRY" ]]; then
    NORMALIZED_ENTRY="$(awk '{$1=$1; print}' <<< "$EXISTING_ENTRY")"

    if [[ "$NORMALIZED_ENTRY" != "$FSTAB_ENTRY" ]]; then
        echo "ERROR: Conflicting mount configuration found."
        echo "Existing: $EXISTING_ENTRY"
        echo "Expected: $FSTAB_ENTRY"
        echo "Review /etc/fstab before proceeding."
        exit 1
    fi

    echo "Persistent mount configuration already exists."
fi

# Refuse to configure the same UUID at another mount point.
OTHER_FSTAB_ENTRY="$(
    awk -v source="UUID=$UUID" -v target="$MOUNT_POINT" '
        $1 !~ /^#/ && $1 == source && $2 != target {
            print
        }
    ' "$FSTAB_FILE"
)"

if [[ -n "$OTHER_FSTAB_ENTRY" ]]; then
    echo "ERROR: This UUID is configured at another mount point."
    echo "$OTHER_FSTAB_ENTRY"
    exit 1
fi

# Prepare the mount point.
echo "=== PREPARING MOUNT POINT ==="

if [[ -L "$MOUNT_POINT" ]]; then
    echo "ERROR: Mount point is a symbolic link."
    exit 1
fi

if [[ -e "$MOUNT_POINT" && ! -d "$MOUNT_POINT" ]]; then
    echo "ERROR: Mount point exists but is not a directory."
    exit 1
fi

if ! mountpoint -q "$MOUNT_POINT"; then

    if [[ -d "$MOUNT_POINT" ]] &&
       [[ -n "$(find "$MOUNT_POINT" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
        echo "ERROR: Mount point contains existing files."
        echo "Refusing to mount over existing data."
        exit 1
    fi

    mkdir -p "$MOUNT_POINT"

    echo "=== MOUNTING EXTERNAL STORAGE ==="

    mount \
        -t "$MOUNT_TYPE" \
        -o "$MOUNT_OPTIONS" \
        "UUID=$UUID" \
        "$MOUNT_POINT"

else
    echo "Storage is already mounted."
fi

# Verify the correct filesystem is mounted.
echo "=== VERIFYING MOUNT ==="

mountpoint -q "$MOUNT_POINT"

MOUNTED_UUID="$(findmnt -n -o UUID --mountpoint "$MOUNT_POINT")"

if [[ "$MOUNTED_UUID" != "$UUID" ]]; then
    echo "ERROR: Mounted filesystem UUID does not match."
    exit 1
fi

ACTIVE_OPTIONS="$(findmnt -n -o OPTIONS --mountpoint "$MOUNT_POINT")"

if [[ ",$ACTIVE_OPTIONS," != *,rw,* ]]; then
    echo "ERROR: Filesystem is not mounted read-write."
    exit 1
fi

findmnt --mountpoint "$MOUNT_POINT"

# Create missing media directories.
echo "=== PREPARING MEDIA DIRECTORIES ==="

for directory in "${MEDIA_DIRECTORIES[@]}"; do

    DIRECTORY_PATH="$MOUNT_POINT/$directory"

    if [[ -L "$DIRECTORY_PATH" ]]; then
        echo "ERROR: Unexpected symbolic link: $DIRECTORY_PATH"
        exit 1
    fi

    if [[ -e "$DIRECTORY_PATH" && ! -d "$DIRECTORY_PATH" ]]; then
        echo "ERROR: Path exists but is not a directory: $DIRECTORY_PATH"
        exit 1
    fi

    if [[ -d "$DIRECTORY_PATH" ]]; then
        echo "Already exists: $DIRECTORY_PATH"
        continue
    fi

    if [[ "$FILESYSTEM" == "ext4" ]]; then
        install -d \
            -o "$USER_ID" \
            -g "$GROUP_ID" \
            -m 0755 \
            "$DIRECTORY_PATH"
    else
        mkdir -p "$DIRECTORY_PATH"
    fi

    echo "Created: $DIRECTORY_PATH"

done

# Verify application user permissions.
echo "=== VERIFYING STORAGE PERMISSIONS ==="

for directory in "${MEDIA_DIRECTORIES[@]}"; do

    DIRECTORY_PATH="$MOUNT_POINT/$directory"

    if ! runuser -u "$STORAGE_USER" -- test -r "$DIRECTORY_PATH" ||
       ! runuser -u "$STORAGE_USER" -- test -x "$DIRECTORY_PATH"; then
        echo "ERROR: Storage user cannot access $DIRECTORY_PATH"
        exit 1
    fi

    echo "Access verified: $DIRECTORY_PATH"

done

# Verify write access to media and synchronization directories.
for directory in "${MEDIA_DIRECTORIES[@]}"; do
    if ! runuser -u "$STORAGE_USER" -- test -w "$MOUNT_POINT/$directory"; then
        echo "ERROR: Storage user cannot write to $MOUNT_POINT/$directory."
        exit 1
    fi
done

# Configure persistent mounting.
echo "=== CONFIGURING PERSISTENT MOUNT ==="

if [[ -z "$EXISTING_ENTRY" ]]; then

    FSTAB_BACKUP="$FSTAB_FILE.picaro-$(date +%Y%m%d-%H%M%S).bak"

    cp -a "$FSTAB_FILE" "$FSTAB_BACKUP"

    echo "Backup created: $FSTAB_BACKUP"

    TEMP_FSTAB="$(mktemp /etc/fstab.picaro.XXXXXX)"

    trap 'rm -f -- "$TEMP_FSTAB"' EXIT

    cp -a "$FSTAB_FILE" "$TEMP_FSTAB"

    {
        printf '\n# Picaro House external media storage\n'
        printf '%s\n' "$FSTAB_ENTRY"
    } >> "$TEMP_FSTAB"

    if ! findmnt --verify --tab-file "$TEMP_FSTAB"; then
        echo "ERROR: Proposed fstab configuration failed validation."
        echo "Original fstab has not been modified."
        exit 1
    fi

    mv "$TEMP_FSTAB" "$FSTAB_FILE"

    trap - EXIT

    systemctl daemon-reload

    echo "Persistent storage mount configured."

else
    echo "No changes to fstab required."
fi

# Final verification.
echo "=== VERIFYING STORAGE CONFIGURATION ==="

findmnt --verify

mountpoint -q "$MOUNT_POINT"

findmnt --mountpoint "$MOUNT_POINT"

echo "=== STORAGE CAPACITY ==="

df -h "$MOUNT_POINT"

echo "=== MEDIA DIRECTORY STRUCTURE ==="

ls -lah "$MOUNT_POINT"

echo "=== DEPLOYMENT VARIABLES ==="

echo "MEDIA_PATH=$MOUNT_POINT"
echo "MEDIA_UUID=$UUID"
echo "PUID=$USER_ID"
echo "PGID=$GROUP_ID"

echo "=== STORAGE SETUP COMPLETE ==="
echo "Finished: $(date -Is)"
echo "Log file: $LOG_FILE"
