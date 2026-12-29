# Zerobyte backups

Zerobyte provides encrypted, versioned backups to an off-host repository such as OneDrive. The Compose project exposes backup sources as read-only mounts; repositories, schedules, retention and restore operations are configured in the Zerobyte UI and are not stored in Git.

## Available paths inside Zerobyte

| Container path | Host source | Purpose |
|---|---|---|
| `/sync` | `${MEDIA_PATH}/sync` | Syncthing-managed emulator saves and states; read-only |
| `/docker` | `${DOCKER_BASE_PATH}` | Application configuration and service data; read-only |
| `/system-backup` | `${SYSTEM_BACKUP_PATH}` | Host/system backup artifacts; read-only |
| `/backups` | `${MEDIA_PATH}/backups` | Database exports and other prepared backup files |

The `/sync` mount is deliberately read-only. Syncthing remains responsible for synchronizing saves between devices; Zerobyte provides independent historical recovery. The storage setup script already creates the RetroArch and Dolphin save directories.

## OneDrive repository setup

1. Configure and authorize an Rclone OneDrive remote on the G3 using the host path configured by `RCLONE_CONFIG_PATH` (default: `/var/lib/picaro-house/rclone`). Keep the Rclone configuration and tokens private; never commit them.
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
- Do not back up movies, TV, downloads or ROM libraries to OneDrive by default. The intent is to protect irreplaceable configuration, documents, and game progress without consuming cloud storage on replaceable media.
- Backups are not proven until a restore test succeeds. Test restoring a disposable save into a separate test directory before relying on the backup.
- Keep the OneDrive/Rclone credentials, Zerobyte application secret and repository encryption password out of Git and out of the backup destination they protect.
- Webtop native OneDrive access is separate from Zerobyte's Rclone backup remote. Treat Webtop's persistent config as sensitive: include hidden account and keyring directories only in an encrypted, access-controlled repository, retain independent recovery passwords, and verify backup and restore while Webtop is stopped. This is a UI-side job, not a Compose change.
- The Pi's configuration is not included by these G3 mounts. Add a separate Pi backup source/job only after establishing a verified transfer or backup artifact from the Pi.

## Deployment

After merging, let Arcane Git Sync deploy the Compose mount change. Verify `/sync` is visible in the Zerobyte container and confirm the OneDrive repository and a test restore before treating the backup plan as operational. No production deployment or backup job is performed by this pull request.
