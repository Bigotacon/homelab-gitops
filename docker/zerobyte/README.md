# Zerobyte backups

Zerobyte v0.47.1 provides encrypted, versioned backups to an off-host repository such as OneDrive. The Compose project exposes backup sources as read-only mounts; repositories, schedules, retention and restore operations are configured in the Zerobyte UI and are not stored in Git.

## Available paths inside Zerobyte

| Container path | Host source | Purpose |
|---|---|---|
| `/sync` | `${MEDIA_PATH}/sync` | Syncthing-managed emulator saves and states; read-only |
| `/docker` | `${DOCKER_BASE_PATH}` | Application configuration and service data; read-only |
| `/system-backup` | `${SYSTEM_BACKUP_PATH}` | Host/system backup artifacts; read-only |
| `/backups` | `${MEDIA_PATH}/backups` | Database exports and other prepared backup files |

The `/sync` mount is deliberately read-only. Syncthing remains responsible for synchronizing saves between devices; Zerobyte provides independent historical recovery. The storage setup script already creates the RetroArch and Dolphin save directories.

## Repository initialization timeout

The Compose service sets `SERVER_IDLE_TIMEOUT=240` seconds. Zerobyte uses this setting for API operations including Restic repository initialization; the upstream default is 60 seconds and the documented maximum is 255 seconds. The longer value accommodates first-time initialization against cloud-backed Rclone remotes. It does not guarantee that a remote operation will succeed: verify the repository contains its Restic `config` file and perform a test backup and restore before relying on it.

## OneDrive repository setup

1. Configure and authorize an Rclone OneDrive remote on the G3 using the host path configured by `RCLONE_CONFIG_PATH` (default: `/var/lib/picaro-house/rclone`). Keep the Rclone configuration and tokens private; never commit them. The directory must exist before the Compose project starts. Zerobyte receives read/write access to this dedicated directory because Rclone must persist refreshed OAuth access/refresh tokens. Do not place unrelated files in this directory; the rest of the host filesystem and the source mounts remain read-only.
2. In Zerobyte, create an Rclone repository targeting the configured OneDrive remote. A suggested destination is `Backups/Picaro-House/G3`.
3. Enable repository encryption and store the repository password/recovery material somewhere independent of the G3 and OneDrive.
4. Run a small initial backup and verify that it completes before adding the remaining jobs.

## G3 backup jobs

Zerobyte owns the schedules and OneDrive snapshot retention. The existing Game
Saves and G3 Application Data jobs are not changed by the database installer.

| Job | Container source | Cadence | Scope |
|---|---|---|---|
| Game Saves | `/sync` | Every 6 hours | All synchronized emulator saves and states, including reorganized folders |
| G3 Application Data | `/docker` | Daily at 03:00 | Existing configuration job with cache and raw SQL data exclusions |
| G3 Database Exports | `/backups/databases` (only `current`) | Daily at 01:30 | Verified logical SQL and SQLite exports |
| Host/system artifacts | `/system-backup` | To be configured | Only artifacts actually produced by a host backup process |

The new database job keeps 3 latest, 7 daily, 4 weekly, 12 monthly and 5
yearly snapshots. It reuses the Game Saves repository. Schedules are expressed
in Zerobyte's configured timezone. The installer does not change the game
save retention policy.

## Database preparation hook

The pre-backup webhook asks the G3 to export RomM MariaDB, BookOrbit and
GG Requestz PostgreSQL, and the explicitly inventoried persistent SQLite
databases. The export uses the existing running database containers and
Python's SQLite backup API, not a raw copy of the live database directories.
Non-persistent Redis, disposable indexes and cache databases are excluded.
The known zero-byte Aurral owner placeholder is skipped only when it has no
journal/WAL/SHM sidecars. Missing required or corrupt files fail the run.

The host service checks database exports, writes a checksum manifest, and
atomically replaces `current` only when all required exports and present
optional exports succeed. Only that folder is selected by the new job.
Incomplete staging is outside the mounted backup source; old one-off
exports are left alone. No database job is launched if the webhook returns
an error. A successful export is not itself proof of a successful OneDrive
upload; check the Zerobyte job result too.

The service is a root-owned systemd unit, not a timer or additional container.
It needs root/Docker access on the host to inspect and export the running
databases. It binds only the private Docker bridge gateway, accepts requests
from the Zerobyte container on `proxynet`, and verifies a generated
per-installation shared credential and fixed request body. It exposes no
shell-command endpoint. Zerobyte does not receive Docker socket access.
The credential is generated locally and stored in a private credential file
and the Zerobyte job configuration, never in Git. Traffic is local plain
HTTP on the Docker network; do not publish or reverse-proxy the hook port.
The hook has a 15-minute export limit and Zerobyte waits up to 16 minutes.

### Install after merging

First redeploy the updated Zerobyte Compose project through Arcane Git Sync.
Use a reviewed checkout of the merged repository on the G3. The following
production example assumes the confirmed `homelab-prod`, `/docker` and
mounted `/mnt/media` paths:

```bash
cd /path/to/homelab-gitops/docker/zerobyte/scripts
sudo bash install-database-hook.sh homelab-prod /docker /mnt/media /mnt/media
sudo python3 /usr/local/libexec/picaro-house/zerobyte/configure-database-job.py
```

The second command checks that the running container can reach the private
hook, asks for the existing Zerobyte API key without echoing it, and creates
the source and enabled daily job. It stops if the job already exists or the
Game Saves repository cannot be uniquely identified. It does not initiate a
backup. If the source was created but the job creation failed, rerun after
resolving the error; the matching source will be reused.

The explicit host installation is necessary because Arcane only deploys
Compose. The code stays versioned in Git, while the root-owned installed
copies live in `/usr/local/libexec/picaro-house/zerobyte`. Re-run the reviewed
installer after updating those scripts, while no backup is running. Do not
run unreviewed code as root.

### Verify the first run

1. Confirm the service is active with
   `systemctl is-active picaro-zerobyte-database-hook.service`.
2. From the Zerobyte UI, run G3 Database Exports and verify the job succeeds.
   Review the host service journal for the PASS/SKIP/FAIL summary:
   `sudo journalctl -u picaro-zerobyte-database-hook.service -n 100 --no-pager`.
3. Verify the exported data locally:
   `sudo sh -c 'cd /mnt/media/backups/databases/current && sha256sum -c SHA256SUMS'`.
4. Restore the snapshot to an isolated test location and verify the checksums
   and SQLite integrity there. Test the SQL dumps using disposable, compatible
   databases (including required PostgreSQL roles/extensions); do not import
   them into production. This deployment has not performed a restore test.
5. After the test restore, review the existing G3 Application Data job and
   exclude live SQLite databases and their sidecars now covered by the export.
   Until that review, any raw SQLite copies are not the authoritative recovery
   files. Restore the matching configuration and verified exports together.

The local export is plaintext and root-only; protect the SSD and keep the
repository recovery password independently. For rollback, disable the
database job in Zerobyte, then disable the host unit; preserve the already
created exports and OneDrive snapshots. Do not stop the hook mid-export.

## Important consistency and scope rules

- Do not back up the entire `/docker` tree as one indiscriminate job. It contains live databases and other runtime data. Prefer application-native exports or database dumps written to `/backups`; include raw database directories only with a verified, application-consistent backup method.
- A read-only bind mount prevents Zerobyte from modifying the source; it does not make a changing database snapshot consistent.
- Do not back up movies, TV, downloads or ROM libraries to OneDrive by default. The intent is to protect irreplaceable configuration, documents, and game progress without consuming cloud storage on replaceable media.
- Backups are not proven until a restore test succeeds. Test restoring a disposable save into a separate test directory before relying on the backup.
- Keep the OneDrive/Rclone credentials, Zerobyte application secret and repository encryption password out of Git and out of the backup destination they protect.
- Webtop native OneDrive access is separate from Zerobyte's Rclone backup remote. Treat Webtop's persistent config as sensitive: include hidden account and keyring directories only in an encrypted, access-controlled repository, retain independent recovery passwords, and verify backup and restore while Webtop is stopped. This is a UI-side job, not a Compose change.
- The Pi's configuration is not included by these G3 mounts. Add a separate Pi backup source/job only after establishing a verified transfer or backup artifact from the Pi.

## Deployment

After merging, let Arcane Git Sync deploy the Compose changes. The persistent `/var/lib/zerobyte` mount and existing `APP_SECRET` are preserved; do not delete or recreate the application data directory. Verify the container is healthy, `/sync` remains visible, and the repository configuration is intact. Then confirm the OneDrive repository and a test restore before treating the backup plan as operational. The pull request itself does not deploy or create the job; follow the explicit host installation above.

## Upgrade notes

- v0.47.1 is the current stable upstream release selected for this deployment. It includes the v0.47.0 bundled Rclone update (1.76.1) and the v0.47.1 fix for an SMB mounting regression introduced in v0.47.0.
- The v0.47.0 release changes the remote-agent protocol to version 3. This Compose project does not enable Zerobyte remote agents, so there are no paired agents to upgrade as part of this change. If remote agents are enabled later, upgrade the server and all agents together.
- The Rclone configuration bind mount is read/write and fails closed if the host configuration directory is missing. This is required for Rclone to persist OAuth token refreshes. The mount is limited to the dedicated `RCLONE_CONFIG_PATH` directory; keep that directory restricted to the service account/root and do not store unrelated host files there.
