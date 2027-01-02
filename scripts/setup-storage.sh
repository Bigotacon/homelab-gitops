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
install -d -m 0750 "$LOG_DIR"
LOG_FILE="$(mktemp "$LOG_DIR/storage-$(date +%Y%m%d-%H%M%S)-XXXXXX.log")"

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
    photos
    roms
    tvshows
    videos
    tdarr-cache
    tv
    backups
    backups/databases
    downloads/aurral
    downloads/metube
    downloads/movies
    downloads/tvshows
    downloads/music
    downloads/incomplete
    downloads/incomplete/slskd
    downloads/incomplete/metube
    sync
    sync/saves
    sync/states
    sync/retroarch
    sync/retroarch/saves
    sync/retroarch/states
    sync/dolphin
    sync/dolphin/GC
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

if [[ "$USER_ID" == 0 || "$GROUP_ID" == 0 ]]; then
    echo "ERROR: Choose a non-root application account and group." >&2
    exit 1
fi

echo "User: $STORAGE_USER"
echo "UID: $USER_ID"
echo "GID: $GROUP_ID"

# Verify required commands.
echo "=== VERIFYING DEPENDENCIES ==="

for cmd in lsblk blkid findmnt jq mount umount mountpoint flock runuser udevadm; do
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

# Order the mount attempt before Docker without making the daemon require the disk.
# Every MEDIA_PATH bind must also disable host-path creation.
LEGACY_OPTIONS="$MOUNT_OPTIONS,nofail,x-systemd.device-timeout=10s"
FSTAB_OPTIONS="$LEGACY_OPTIONS,x-systemd.before=docker.service"
FSTAB_ENTRY="UUID=$UUID $MOUNT_POINT $MOUNT_TYPE $FSTAB_OPTIONS 0 $FSCK_PASS"
LEGACY_ENTRY="UUID=$UUID $MOUNT_POINT $MOUNT_TYPE $LEGACY_OPTIONS 0 $FSCK_PASS"
MARKER="# Picaro House external media storage"

echo "=== CHECKING EXISTING STORAGE CONFIGURATION ==="
if [[ ! -f "$FSTAB_FILE" || -L "$FSTAB_FILE" ]]; then
    echo "ERROR: Expected a regular /etc/fstab file."
    exit 1
fi
EXISTING_ENTRY="$(awk -v target="$MOUNT_POINT" '$1 !~ /^#/ && $2 == target {print}' "$FSTAB_FILE")"
UPDATE_FSTAB=true
if [[ -n "$EXISTING_ENTRY" ]]; then
    if [[ "$(awk '{$1=$1; print}' <<< "$EXISTING_ENTRY")" == "$FSTAB_ENTRY" ]]; then
        UPDATE_FSTAB=false
    elif [[ "$EXISTING_ENTRY" == "$LEGACY_ENTRY" ]] &&
        awk -v marker="$MARKER" -v old="$LEGACY_ENTRY" '
            prev == marker && $0 == old { found = 1 }
            { prev = $0 }
            END { exit !found }
        ' "$FSTAB_FILE"; then
        echo "Upgrading the previous Picaro House entry for this drive."
    else
        echo "ERROR: Conflicting mount configuration for $MOUNT_POINT. Review /etc/fstab."
        exit 1
    fi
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
    exit 1
fi

# Never unmount a pre-existing mount or a replacement mounted by another process.
NEW_MOUNT_ID=""
TEMP_FSTAB=""
cleanup() {
    local status=$?
    if [[ -n "$TEMP_FSTAB" ]]; then rm -f -- "$TEMP_FSTAB"; fi
    if (( status != 0 )) && [[ -n "$NEW_MOUNT_ID" ]] &&
       [[ "$(findmnt -n -o ID --mountpoint "$MOUNT_POINT")" == "$NEW_MOUNT_ID" ]]; then
        exec 8<&-
        umount -- "$MOUNT_POINT" || echo "WARNING: Could not unmount $MOUNT_POINT. Check for open files." >&2
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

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
    # Hold a reference until cleanup. Linux can recycle a detached mount's
    # numeric ID immediately once its last reference has been dropped.
    exec 8<"$MOUNT_POINT"
    NEW_MOUNT_ID="$(awk '$1 == "mnt_id:" { print $2 }' /proc/self/fdinfo/8)"
    [[ "$NEW_MOUNT_ID" =~ ^[0-9]+$ ]]
else
    echo "Storage is already mounted."
fi

# Verify existing and fresh mounts equally, including the native NTFS/exFAT
# ownership and masks. A matching UUID alone could also be a subtree bind.
verify_mount() {
    local active_options option
    local -a required
    if [[ -n "$NEW_MOUNT_ID" && "$(findmnt -n -o ID --mountpoint "$MOUNT_POINT")" != "$NEW_MOUNT_ID" ]]; then
        echo "ERROR: The media mount changed during setup."
        exit 1
    fi
    if ! mountpoint -q "$MOUNT_POINT" ||
       [[ "$(findmnt -n -o UUID --mountpoint "$MOUNT_POINT")" != "$UUID" ||
          "$(findmnt -n -o FSTYPE --mountpoint "$MOUNT_POINT")" != "$MOUNT_TYPE" ||
          "$(findmnt -n -o FSROOT --mountpoint "$MOUNT_POINT")" != / ]]; then
        echo "ERROR: Expected the root of $MOUNT_TYPE UUID=$UUID at $MOUNT_POINT."
        exit 1
    fi
    active_options="$(findmnt -n -o OPTIONS --mountpoint "$MOUNT_POINT")"
    IFS=, read -ra required <<< "$MOUNT_OPTIONS"
    for option in "${required[@]}"; do
        if [[ ",$active_options," != *",$option,"* ]]; then
            echo "ERROR: $MOUNT_POINT is missing required mount option $option."
            exit 1
        fi
    done
}

echo "=== VERIFYING MOUNT ==="
verify_mount

# Reuse a Windows-style Media directory. Refuse to guess when there are
# multiple candidate trees, even if one appears empty.
MEDIA_PATH="$MOUNT_POINT"
shopt -s nullglob
candidates=("$MOUNT_POINT"/[Mm][Ee][Dd][Ii][Aa])
shopt -u nullglob
if (( ${#candidates[@]} > 1 )); then
    echo "ERROR: Multiple Media directories found. Review the disk layout before continuing."
    exit 1
fi
if (( ${#candidates[@]} == 1 )); then
    MEDIA_PATH="${candidates[0]}"
    if [[ -L "$MEDIA_PATH" || ! -d "$MEDIA_PATH" ]] || mountpoint -q "$MEDIA_PATH"; then
        echo "ERROR: Expected a plain Media directory on this disk."
        exit 1
    fi
    for directory in "${MEDIA_DIRECTORIES[@]}"; do
        [[ "$directory" != */* ]] || continue
        if [[ -e "$MOUNT_POINT/$directory" || -L "$MOUNT_POINT/$directory" ]]; then
            echo "ERROR: Both $MEDIA_PATH and $MOUNT_POINT/$directory exist. Reconcile the libraries first."
            exit 1
        fi
    done
fi
echo "Using media directory: $MEDIA_PATH"

# Check parent directories before children. Reject symlinks and nested mounts
# throughout the managed tree before writing to any directory.
check_directory() {
    local path="$1" access
    if [[ -L "$path" || ( -e "$path" && ! -d "$path" ) ]] || mountpoint -q "$path"; then
        echo "ERROR: Expected a plain directory on the media drive: $path"
        exit 1
    fi
    if [[ -d "$path" ]]; then
        for access in -r -w -x; do
            if ! runuser -u "$STORAGE_USER" -- test "$access" "$path"; then
                echo "ERROR: $STORAGE_USER requires read, write and traverse access to $path."
                exit 1
            fi
        done
    fi
}
for directory in "${MEDIA_DIRECTORIES[@]}"; do
    check_directory "$MEDIA_PATH/$directory"
done

# Validate a same-directory candidate before making any changes to the library.
if [[ "$UPDATE_FSTAB" == true ]]; then
    TEMP_FSTAB="$(mktemp /etc/fstab.picaro.XXXXXX)"
    cp -a -- "$FSTAB_FILE" "$TEMP_FSTAB"
    if [[ -n "$EXISTING_ENTRY" ]]; then
        awk -v old="$LEGACY_ENTRY" -v new="$FSTAB_ENTRY" \
            '{ if ($0 == old) $0 = new; print }' "$FSTAB_FILE" > "$TEMP_FSTAB"
    else
        printf '\n%s\n%s\n' "$MARKER" "$FSTAB_ENTRY" >> "$TEMP_FSTAB"
    fi
    if ! findmnt --verify --tab-file "$TEMP_FSTAB"; then
        echo "ERROR: Proposed fstab configuration failed validation. Original is unchanged."
        exit 1
    fi
else
    findmnt --verify
fi

verify_mount
echo "=== PREPARING MEDIA DIRECTORIES ==="
for directory in "${MEDIA_DIRECTORIES[@]}"; do
    path="$MEDIA_PATH/$directory"
    if [[ ! -d "$path" ]]; then
        if [[ "$FILESYSTEM" == ext4 ]]; then
            mode=0755
            if [[ "$directory" == backups/databases || "$directory" == photos ]]; then
                mode=0700
            fi
            install -d -o "$USER_ID" -g "$GROUP_ID" -m "$mode" "$path"
        else
            mkdir -- "$path"
        fi
        check_directory "$path"
        echo "Created: $path"
    fi
done

verify_mount
if [[ "$UPDATE_FSTAB" == true ]]; then
    FSTAB_BACKUP="$(mktemp "$FSTAB_FILE.picaro-$(date +%Y%m%d-%H%M%S)-XXXXXX.bak")"
    cp -a -- "$FSTAB_FILE" "$FSTAB_BACKUP"
    echo "Backup created: $FSTAB_BACKUP"
    mv -- "$TEMP_FSTAB" "$FSTAB_FILE"
    TEMP_FSTAB=""
    if ! systemctl daemon-reload; then
        echo "ERROR: systemd reload failed. Restoring /etc/fstab."
        mv -- "$FSTAB_BACKUP" "$FSTAB_FILE"
        systemctl daemon-reload || echo "WARNING: Check systemd before rebooting." >&2
        exit 1
    fi
    echo "Persistent storage mount configured."
else
    echo "No changes to fstab required."
fi

echo "=== STORAGE CAPACITY ==="

df -h "$MOUNT_POINT"

echo "=== DEPLOYMENT VARIABLES ==="

echo "MEDIA_PATH=$MEDIA_PATH"
echo "MEDIA_UUID=$UUID"
echo "PUID=$USER_ID"
echo "PGID=$GROUP_ID"

echo "=== STORAGE SETUP COMPLETE ==="
echo "Finished: $(date -Is)"
echo "Log file: $LOG_FILE"
