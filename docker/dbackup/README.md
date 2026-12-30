# DBackup

Database-consistent local exports for Zerobyte to upload to OneDrive. Official image pinned to v5.1.0 with its native health check and a ten-minute graceful shutdown. No custom backup scripts, SSH or Docker socket.

## Setup

The G3 bootstrap and storage scripts provision the internal `backupnet`, DBackup data directory and `${MEDIA_PATH}/backups/databases`. On an existing host, ensure these prerequisites are in place **before** redeploying the database projects or DBackup. Create `backupnet` with `docker network create --internal backupnet` if absent; verify its driver is bridge and Internal is true. Provision the export directory on the mounted media disk, owned by the configured PUID/PGID, with mode 0700 on ext4. Do not change ownership or permissions of existing exports without inspecting them first. DBackup initializes its own data directory.

In Arcane, use the shared host paths and PUID/PGID. Generate DBACKUP_ENCRYPTION_KEY with `openssl rand -hex 32` and DBACKUP_AUTH_SECRET with `openssl rand -base64 32`; retain both securely outside the host and reuse them across upgrades. Set DBACKUP_TRUSTED_PROXIES to Traefik's actual address or narrow CIDR on proxynet. Set DBACKUP_ALLOWED_CIDRS to the trusted client IPs/CIDRs (LAN or authorized Tailscale clients), not the proxy subnet or the internet. The Traefik allowlist uses the request's remote address, not a client-supplied forwarding header. Verify allowed and denied access and create the first admin account from a trusted client.

Production and development use `https://dbackup.${TRAEFIK_BASE_DOMAIN}` through their respective Traefik instances (development example: https://dbackup.example.duckdns.org). Development requires equivalent source directories and network. No host port or database port is published.

## Sources

Configure RomM (romm-db:3306, romm), BookOrbit (bookorbit-db:5432, bookorbit), GG Requestz (ggrequestz-db:5432, ggrequestz) with appropriate backup credentials in the UI. Prefer dedicated least-privilege backup credentials where supported. Verify dump permissions and PostgreSQL pgvector restoration.

SQLite local sources:

- /sources/jellyfin/library/data/data/jellyfin.db
- /sources/aurral/config/aurral.db
- /sources/seerr/config/db/db.sqlite3
- /sources/zerobyte/data/zerobyte.db
- /sources/romm-sync-bridge/romm_sync.db

Read-only parent mounts expose WAL/SHM alongside databases. Confirm the configured runtime UID/GID can read each database and its sidecars and traverse its parent, and can write to /backups. Test the actual online backup while each app runs; a read-only WAL database may require existing readable WAL/SHM files. If access fails, inspect the exact files and review a narrow permission fix; do not run DBackup as root, make sources writable, use SQLite immutable mode on live data, or recursively change permissions. Restore to isolated writable locations, never over live databases. The empty Aurral server-owner placeholder is not a source.

## Scheduling and recovery

Use native backups for Arcane and the *arr applications. Configure daily encrypted DBackup jobs with local destination /backups and short local retention (suggest three successful copies), staggered before Zerobyte's daily export job. Enable Discord failure alerts. Zerobyte already mounts MEDIA_PATH/backups as /backups; add a source /backups/databases and a daily OneDrive job. Independent schedules do not guarantee fresh exports: monitor successful runs and timestamps. Do not remove existing backup coverage until restores pass. Preserve the existing Game Saves job and its retention.

Enable DBackup's native **Settings → Configuration backup** with the local destination, a Vault encryption key and a daily schedule before the OneDrive upload. Download the recovery kit for every backup encryption key and keep it independently of the host and the backup repository. Keep the configuration backup and its metadata together. The settings export protects DBackup's connections and jobs; raw copies of the live DBackup database are not the recovery plan.

Test restore of each engine and application before relying on backups. If the reverted Zerobyte webhook installer was ever run, disable its old job and host unit separately after confirming no export is running; preserve existing exports and OneDrive snapshots.

Upstream: [installation](https://docs.dbackup.app/user-guide/installation), [SQLite](https://docs.dbackup.app/user-guide/sources/sqlite) and [configuration backup](https://docs.dbackup.app/user-guide/features/system-backup).

Runtime permissions, proxy access and restore behavior require validation on the actual host. The image uses a published version tag; a registry digest has not been independently verified.
