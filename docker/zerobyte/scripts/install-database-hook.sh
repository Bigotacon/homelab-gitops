#!/usr/bin/env bash
# Install reviewed files from the checkout into root-owned host locations.
set -Eeuo pipefail
umask 077

if [[ "$EUID" != 0 || "$#" != 4 ]]; then
    echo "Usage: sudo bash install-database-hook.sh HOSTNAME DOCKER_BASE_PATH MEDIA_PATH MEDIA_MOUNT_POINT" >&2
    exit 1
fi
expected_host=$1
docker_base=$2
media=$3
media_mount=$4
[[ "$expected_host" =~ ^[a-zA-Z0-9.-]+$ && "$(hostname -s)" == "$expected_host" ]] ||
    { echo "Wrong host" >&2; exit 1; }
for p in "$docker_base" "$media" "$media_mount"; do
    [[ "$p" =~ ^/[a-zA-Z0-9._/-]+$ && -d "$p" && "$(realpath -e -- "$p")" == "$p" ]] ||
        { echo "Invalid configured path" >&2; exit 1; }
done
mountpoint -q "$media_mount" || { echo "Media is not mounted" >&2; exit 1; }
[[ "$media" == "$media_mount" || "$media" == "$media_mount/"* ]] ||
    { echo "Media path is not on the configured mount" >&2; exit 1; }
[[ -d "$media/backups" && "$(realpath -e "$media/backups")" == "$media/backups" ]] ||
    { echo "Backup directory missing or unsafe" >&2; exit 1; }
for cmd in docker python3 openssl systemctl install; do
    command -v "$cmd" >/dev/null || { echo "Missing dependency: $cmd" >&2; exit 1; }
done
systemctl is-active --quiet docker.service || { echo "Docker is not running" >&2; exit 1; }
src="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
config_dir=/etc/picaro-house/zerobyte-database
lib_dir=/usr/local/libexec/picaro-house/zerobyte
unit=picaro-zerobyte-database-hook.service
for f in database-backup.py database-hook.py configure-database-job.py "$unit"; do
    [[ -f "$src/$f" && ! -L "$src/$f" ]] || { echo "Missing or unsafe installer input: $f" >&2; exit 1; }
done
for d in "$config_dir" "$lib_dir"; do
    if [[ -e "$d" || -L "$d" ]]; then
        [[ -d "$d" && "$(realpath -e "$d")" == "$d" && "$(stat -c %u "$d")" == 0 ]] ||
            { echo "Unsafe install directory" >&2; exit 1; }
    fi
done
install -d -o root -g root -m 0700 "$config_dir" "$lib_dir"
# Preserve the hook credential across subsequent upgrades.
secret="$config_dir/hook-secret"
if [[ -e "$secret" || -L "$secret" ]]; then
    [[ -f "$secret" && ! -L "$secret" && "$(stat -c %u:%a "$secret")" == 0:600 ]] ||
        { echo "Unsafe existing hook credential" >&2; exit 1; }
else
    (set -o noclobber; openssl rand -hex 32 > "$secret")
fi
if [[ "$(wc -c < "$secret")" != 65 ]] || ! grep -Eq '^[a-f0-9]{64}$' "$secret"; then
    echo "Invalid hook credential format" >&2
    exit 1
fi
# The test script may already have created this directory; never change its permissions.
dest="$media/backups/databases"
if [[ -e "$dest" || -L "$dest" ]]; then
    [[ -d "$dest" && "$(realpath -e "$dest")" == "$dest" && "$(stat -c %u:%a "$dest")" == 0:700 ]] ||
        { echo "Database export directory must already be private and root-owned" >&2; exit 1; }
else
    install -d -o root -g root -m 0700 "$dest"
fi
config_tmp="$(mktemp "$config_dir/.paths.XXXXXX")"
trap 'rm -f -- "$config_tmp"' EXIT
printf 'EXPECTED_HOSTNAME=%s\nDOCKER_BASE_PATH=%s\nMEDIA_PATH=%s\nMEDIA_MOUNT_POINT=%s\n' \
    "$expected_host" "$docker_base" "$media" "$media_mount" > "$config_tmp"
mv -f -- "$config_tmp" "$config_dir/paths.env"
for f in database-backup.py database-hook.py configure-database-job.py; do
    install -o root -g root -m 0700 "$src/$f" "$lib_dir/$f"
done
install -o root -g root -m 0644 "$src/$unit" "/etc/systemd/system/$unit"
systemctl daemon-reload
systemctl enable "$unit"
systemctl restart "$unit"
systemctl is-active --quiet "$unit"
echo "Installed the database hook. No backup was started; configure the Zerobyte job next."
