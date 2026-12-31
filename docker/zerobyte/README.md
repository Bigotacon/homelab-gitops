# Zerobyte backups

Zerobyte v0.47.1 provides encrypted, versioned backups to an off-host repository such as OneDrive. The Compose project exposes backup sources as read-only mounts; repositories, schedules, retention and restore operations are configured in the Zerobyte UI and are not stored in Git.

## Available paths inside Zerobyte

| Container path | Host source | Purpose |
|---|---|---|
| `/sync` | `${MEDIA_PATH}/sync` | Syncthing-managed emulator saves and states; read-only |
| `/docker` | `${DOCKER_BASE_PATH}` | Application configuration and service data; read-only |
| `/system-backup` | `${SYSTEM_BACKUP_PATH}` | Host/system backup artifacts; read-only |
| `/photos` | `${MEDIA_PATH}/photos` | Immich photos and videos; read-only |
| `/backups` | `${MEDIA_PATH}/backups` | Database exports and other prepared backup files |

The `/sync` mount is deliberately read-only. Syncthing remains responsible for synchronizing saves between devices; Zerobyte provides independent historical recovery. The storage setup script already creates the RetroArch and Dolphin save directories.

## Repository initialization timeout

The Compose service sets `SERVER_IDLE_TIMEOUT=240` seconds. Zerobyte uses this setting for API operations including Restic repository initialization; the upstream default is 60 seconds and the documented maximum is 255 seconds. The longer value accommodates first-time initialization against cloud-backed Rclone remotes. It does not guarantee that a remote operation will succeed: verify the repository contains its Restic `config` file and perform a test backup and restore before relying on it.

## OneDrive repository setup

1. Configure and authorize an Rclone OneDrive remote on the G3 using the host path configured by `RCLONE_CONFIG_PATH` (default: `/var/lib/picaro-house/rclone`). Keep the Rclone configuration and tokens private; never commit them. The directory must exist before the Compose project starts. Zerobyte receives read/write access to this dedicated directory because Rclone must persist refreshed OAuth access/refresh tokens. Do not place unrelated files in this directory; the rest of the host filesystem and the source mounts remain read-only.
2. In Zerobyte, create an Rclone repository targeting the configured OneDrive remote. A suggested destination is `Backups/Picaro-House/G3`.
3. Enable repository encryption and store the repository password/recovery material somewhere independent of the G3 and OneDrive.
4. Run a small initial backup and verify that it completes before adding the remaining jobs.

## Suggested backup jobs

Create these jobs in the Zerobyte UI after confirming the mounted paths are visible:

| Source path | Suggested cadence | Notes |
|---|---|---|
| `/sync/retroarch/saves` | Hourly | Small, actively changing game saves |
| `/sync/dolphin/GC` | Hourly | Dolphin GameCube memory-card/save data |
| `/sync/retroarch/states` | Daily | Save states can be larger and more emulator/version-sensitive |
| `/sync/saves` and `/sync/states` | Daily, if used | Legacy directories; avoid duplicate jobs if they overlap the active folders |
| Selected application configuration directories under `/docker` | Daily | Select only application data that is safe to back up while running |
| `/docker/webtop/config` | While Webtop is stopped | Encrypted backup of desktop state, Online Accounts and keyring; verify restore |
| `/system-backup` | Daily | Back up the artifacts actually produced by the host backup process |
| `/backups` | Daily | Back up verified database exports and other prepared backup files |

These are proposed schedules, not preconfigured jobs. Configure retention in the UI (a practical starting point is 24 hourly, 30 daily, 12 weekly and 12 monthly snapshots, subject to OneDrive capacity and Zerobyte's available retention controls).

## Important consistency and scope rules

- Do not back up the entire `/docker` tree as one indiscriminate job. It contains live databases and other runtime data. Prefer application-native exports or database dumps written to `/backups`; include raw database directories only with a verified, application-consistent backup method.
- A read-only bind mount prevents Zerobyte from modifying the source; it does not make a changing database snapshot consistent.
- Do not back up Tdarr's disposable cache (`MEDIA_PATH/tdarr-cache`) or legacy `/docker/tdarr/cache` and `/docker/tdarr/logs`. The new external cache is not mounted into Zerobyte by this Compose project; verify any separately configured backup sources/excludes in the UI. Select Tdarr server/configs only with a consistent backup method. Do not back up movies, TV, downloads or ROM libraries to OneDrive by default. The intent is to protect irreplaceable configuration, documents, and game progress without consuming cloud storage on replaceable media.
- Backups are not proven until a restore test succeeds. Test restoring a disposable save into a separate test directory before relying on the backup.
- Keep the OneDrive/Rclone credentials, Zerobyte application secret and repository encryption password out of Git and out of the backup destination they protect.
- Webtop native OneDrive access is separate from Zerobyte's Rclone backup remote. Treat Webtop's persistent config as sensitive: include hidden account and keyring directories only in an encrypted, access-controlled repository, retain independent recovery passwords, and verify backup and restore while Webtop is stopped. This is a UI-side job, not a Compose change.
- The Pi's configuration is not included by these G3 mounts. Add a separate Pi backup source/job only after establishing a verified transfer or backup artifact from the Pi.

## Immich photo backup

Before merging the Immich onboarding PR, create `MEDIA_PATH/photos` on the verified mounted SSD. The read-only mount fails closed if the directory is missing; existing Zerobyte jobs must remain intact. Configure a OneDrive photo job and verify the existing database-export job covers DBackup's Immich dump. Follow the [Immich backup and recovery instructions](../immich/README.md#backup-and-recovery) for ordering, retention and restore testing. Do not include the live PostgreSQL data directory or caches.

## Deployment

After merging, let Arcane Git Sync deploy the image upgrade. The persistent `/var/lib/zerobyte` mount and existing `APP_SECRET` are preserved; do not delete or recreate the application data directory. Verify the container is healthy, `/sync` remains visible, and the repository configuration is intact. Then confirm the OneDrive repository and a test restore before treating the backup plan as operational. No production deployment or backup job is performed by this pull request.

## Upgrade notes

- v0.47.1 is the current stable upstream release selected for this deployment. It includes the v0.47.0 bundled Rclone update (1.76.1) and the v0.47.1 fix for an SMB mounting regression introduced in v0.47.0.
- The v0.47.0 release changes the remote-agent protocol to version 3. This Compose project does not enable Zerobyte remote agents, so there are no paired agents to upgrade as part of this change. If remote agents are enabled later, upgrade the server and all agents together.
- The Rclone configuration bind mount is read/write and fails closed if the host configuration directory is missing. This is required for Rclone to persist OAuth token refreshes. The mount is limited to the dedicated `RCLONE_CONFIG_PATH` directory; keep that directory restricted to the service account/root and do not store unrelated host files there.
