# DBackup

Database-consistent local exports for Zerobyte to upload to OneDrive. Official image pinned to v5.1.0 with its native health check and a ten-minute graceful shutdown. No custom backup scripts, SSH or Docker socket.

## Setup

The G3 bootstrap and storage scripts provision the internal `backupnet`, DBackup data directory and `${MEDIA_PATH}/backups/databases`. On an existing host, ensure these prerequisites are in place **before** redeploying the database projects or DBackup. Create `backupnet` with `docker network create --internal backupnet` if absent; verify its driver is bridge and Internal is true. Provision the export directory on the mounted media disk, owned by the configured PUID/PGID, with mode 0700 on ext4. Do not change ownership or permissions of existing exports without inspecting them first. DBackup initializes its own data directory. Before redeploying DBackup, verify that the existing Maintainerr host data directory (`${DOCKER_BASE_PATH}/maintainerr`) exists and that its database and SQLite sidecars are readable by DBackup's PUID/PGID. The guarded mount intentionally fails if the directory is missing.

In Arcane, use the shared host paths and PUID/PGID. Set the native ENCRYPTION_KEY in Arcane before syncing; generate it once with `openssl rand -hex 32` and retain it securely outside the host. Reuse the same key across redeployments. Set the native BETTER_AUTH_SECRET in Arcane before syncing; generate it with `openssl rand -base64 32` and retain it across redeployments. Use actual generated secrets, not the example placeholders. No trusted proxy override is supplied by Compose; by default DBackup trusts only loopback proxies, so requests through Traefik may share one client address for rate limits and audit logs. Verify reverse proxy behavior before relying on this deployment. Use the existing Traefik routing and network access controls. Verify that access is restricted to trusted clients before starting DBackup, and create the first admin account from a trusted client. No DBackup-specific IP allowlist is configured.

Production and development use `https://dbackup.${TRAEFIK_BASE_DOMAIN}` through their respective Traefik instances (development example: https://dbackup.example.duckdns.org). Development requires equivalent source directories and network. No host port or database port is published.

## Sources

Configure RomM (romm-db:3306, romm), BookOrbit (bookorbit-db:5432, bookorbit), GG Requestz (ggrequestz-db:5432, ggrequestz) with appropriate backup credentials in the UI. Add Paperless-ngx (`paperless-db:5432`, database and login `paperless`, existing `PAPERLESS_DB_PASSWORD` from Arcane) and Immich (`immich-db:5432`, database `immich`, login `postgres`, existing `DB_PASSWORD` from Arcane). Prefer dedicated least-privilege backup credentials where supported. Verify dump permissions and PostgreSQL pgvector restoration.

SQLite local sources:

- /sources/jellyfin/library/data/data/jellyfin.db
- /sources/aurral/config/aurral.db
- /sources/seerr/config/db/db.sqlite3
- /sources/zerobyte/data/zerobyte.db
- /sources/romm-sync-bridge/romm_sync.db
- /sources/maintainerr/maintainerr.sqlite (verify actual filename and readability before creating the job)

Read-only parent mounts expose WAL/SHM alongside databases. Confirm the configured runtime UID/GID can read each database and its sidecars and traverse its parent, and can write to /backups. Test the actual online backup while each app runs; a read-only WAL database may require existing readable WAL/SHM files. If access fails, inspect the exact files and review a narrow permission fix; do not run DBackup as root, make sources writable, use SQLite immutable mode on live data, or recursively change permissions. Restore to isolated writable locations, never over live databases. The empty Aurral server-owner placeholder is not a source.

## Scheduling and recovery

Use native backups for Arcane and the *arr applications. Configure daily encrypted DBackup jobs with local destination /backups and short local retention (suggest three successful copies), staggered before Zerobyte's daily export job. Enable Discord failure alerts. Zerobyte already mounts MEDIA_PATH/backups as /backups; add a source /backups/databases and a daily OneDrive job. Independent schedules do not guarantee fresh exports: monitor successful runs and timestamps. Do not remove existing backup coverage until restores pass. Preserve the existing Game Saves job and its retention.

Enable DBackup's native **Settings → Configuration backup** with the local destination, a Vault encryption key and a daily schedule before the OneDrive upload. Download the recovery kit for every backup encryption key and keep it independently of the host and the backup repository. Keep the configuration backup and its metadata together. The settings export protects DBackup's connections and jobs; raw copies of the live DBackup database are not the recovery plan.

Test restore of each engine and application before relying on backups. If the reverted Zerobyte webhook installer was ever run, disable its old job and host unit separately after confirming no export is running; preserve existing exports and OneDrive snapshots.

Upstream: [installation](https://docs.dbackup.app/user-guide/installation), [SQLite](https://docs.dbackup.app/user-guide/sources/sqlite) and [configuration backup](https://docs.dbackup.app/user-guide/features/system-backup).

Runtime permissions, proxy access and restore behavior require validation on the actual host. The image uses a published version tag; a registry digest has not been independently verified.
