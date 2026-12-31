# Immich

Self-hosted family photo and video library with iOS automatic uploads, timeline,
albums, partner sharing, face recognition and natural-language search. Immich
v4.0.1 is the stable release selected for this project. No optional FUTO cloud
backup subscription, SSO, custom worker or additional backup engine is used.

## Architecture

The four upstream components are retained: server, machine learning, Valkey
and PostgreSQL 19 with VectorChord. The pinned PostgreSQL image is the regular
fresh-install image, not the upgrade variant. The server and ML versions must
be upgraded together in one reviewed PR. The server and database manifest
digests come from their published GitHub package versions; Valkey uses the
upstream release Compose digest. ML uses the published v4.0.1 tag.

Only the server joins proxynet and is routed on port 2283. PostgreSQL also
joins the existing internal backupnet for DBackup. No host database, cache,
ML or application port is published. The project backend provides outbound
connectivity for model downloads, without exposing those services to Traefik.

| Host path | Container path | Purpose |
|---|---|---|
| `MEDIA_PATH/photos` | `/data` (server) | All Immich-managed photos, videos and derived media |
| `DOCKER_BASE_PATH/immich/postgres` | `/var/lib/postgresql/data` | Live database on host application storage |
| `DOCKER_BASE_PATH/immich/cache` | `/cache` (server) | Rebuildable server cache |
| `DOCKER_BASE_PATH/immich/model-cache` | `/cache` (ML) | Downloaded ML models, rebuildable |

On production, the library is `/mnt/media/photos` on the existing mounted SSD.
Do not edit, rename or remove the managed files directly.

## Before merge and deployment

**Before approving a merge**, create the photos directory on the verified
external SSD. Zerobyte's new read-only mount intentionally fails if the source
does not exist, and an Arcane sync of main may recreate Zerobyte.

On G3, first verify `findmnt --mountpoint /mnt/media`, the expected disk UUID,
ext4 filesystem, available space and `ls -ld /mnt/media/photos` if it exists.
If the directory is absent and the mounted disk is confirmed, create just that
directory with `sudo install -d -m 0700 -o "$(id -u)" -g "$(id -g)" /mnt/media/photos`
(as the regular application user). Do not create it on the underlying root
filesystem if the SSD is absent. The existing storage provisioning script also
prepares it on a fresh installation. Never recursively change existing photo
library permissions or overwrite existing data. Confirm server write access and
Zerobyte read access during deployment.

Check `docker network inspect proxynet backupnet`; backupnet must be internal.
Verify `ls -l /dev/dri` on G3, including renderD128. Check available RAM and SSD
capacity with `free -h` and `df -h /mnt/media /docker`. Confirm the prior
Zerobyte export and existing backup jobs are healthy before its redeploy.

After PR approval, configure Arcane Git Sync for `docker/immich` on main with
the existing shared DOCKER_BASE_PATH, MEDIA_PATH, TZ and TRAEFIK_BASE_DOMAIN
values. Store the native DB_PASSWORD as a project secret (generate once with
`openssl rand -hex 32`); preserve it in independent recovery records. Do not
commit the real .env, or expect the root environment to load automatically.
The placeholder in .env.example is for validation only.

Traefik serves the UI at `https://immich.<base-domain>` (development example:
https://immich.example.duckdns.org). The PR increases the existing websecure
entrypoint read and idle timeouts to 600 seconds per Immich's proxy guidance;
this is a shared entrypoint change, not a separate proxy. Test a large video
upload as well as normal HTTPS routing after the planned Traefik redeploy.
Set up the first admin account immediately from a trusted client before
allowing untrusted access. Use individual family user accounts and native
authentication; do not add WAN port forwards. Verify the actual access policy
of the existing Traefik endpoint (a DuckDNS name is not an access control).
For trusted remote access, use the existing Tailscale connectivity and ensure
the hostname resolves to a reachable G3 address with a valid TLS certificate.
If the gateway cannot hairpin NAT, use the existing local DNS override approach
for the Immich hostname; verify the same URL on home Wi-Fi and cellular with
Tailscale connected. No router, DNS or Tailscale changes are made by this PR.

For local development, use distinct paths and a development domain, precreate
the photos directory on the intended media drive, configure both external
networks, and never use production photos, credentials or database. If /dev/dri
is not available (e.g. Docker Desktop/WSL), create an untracked local override
file outside Git that resets server devices:

```yaml
services:
  immich-server:
    devices: !reset []
```

With Compose v2 supporting !reset, pass that override explicitly after
docker-compose.yml using a second -f argument for local validation and start (check that rendered devices is empty).
Use software transcoding in the development UI. Follow the repository's
two-env-file convention and do not start a duplicate Arcane project.

## G3 performance

The N150 has four CPU cores and the G3 has 16 GB RAM. Immich's recommended
standalone host is four cores and 8 GB RAM (minimum two cores and 6 GB);
the G3 shares its resources with other services, so this is not a guarantee
of available capacity. Expect initial import, previews, video conversion and
indexing to be the expensive phase. Budget an additional 10–20% of the original
library size for derived media on average, plus database, model and server
caches; check actual free space before importing either phone.

- The server has the upstream /dev/dri device mapping for Intel Quick Sync.
  In Administration > Settings > Video Transcoding, select Quick Sync and
  enable hardware decoding where supported after confirming access to the
  render node. Leave the default policy unless playback testing indicates
  otherwise. Test a real video job and look for hardware encoder usage,
  not just a healthy container. This does not alter the original video.
- ML initially uses the same-version CPU image. Smart Search, facial
  recognition and OCR are available without GPU ML. Start with job concurrency
  of one for resource-intensive jobs (especially video, search and faces),
  and upload one phone at a time while monitoring Beszel, memory and SSD
  free space. Avoid running bulk imports during heavy Jellyfin use or backups.
  Pause or disable ML features in the UI if needed.
- OpenVINO is an upstream option for Intel GPUs using the matching
  -openvino image tag and /dev/dri mapping in the ML service. Defer that
  change until a baseline is measured: the iGPU is shared with video
  transcoding and OpenVINO can consume more RAM. No second GPU service or
  custom ML code is needed.

## iPhone onboarding

1. Create separate family accounts in the web UI; use albums or partner
   sharing for photos intentionally shared with the family.
2. Install the official Immich iOS app and sign in using the HTTPS URL.
3. Grant photo-library access (full access to back up the full library),
   select the camera roll and any desired albums, enable automatic backup
   and iOS Background App Refresh. Start on Wi-Fi and power, with enough
   free space to fetch iCloud-only originals if applicable.
4. Open the app and let its first upload finish. Verify photo and video
   counts, sample original downloads, Live Photos, and the web timeline.
   iOS controls background scheduling; it is not guaranteed to upload
   immediately or continuously, especially if the app is force-quit or
   the device has limited power, storage or connectivity. Periodically open
   the app and verify pending uploads. Test uploads away from home separately.
5. Only after the server library and verified off-site backup/restore contain
   the relevant assets, use Immich's native Free Up Space feature with a
   conservative cutoff and small batches. This removes backed-up assets from
   the phone, not Immich. Deletion from the iOS library also propagates to
   iCloud Photos and other Apple devices if iCloud Photos is enabled.
   Review the Recently Deleted album and do not empty it until recovery is
   confirmed. Do not delete server assets via the Immich trash to reclaim
   phone storage. Repeat the checks before any larger cleanup.

## Backup and recovery

Use the existing two backup services, not FUTO Backups. Database dumps and
the actual photo filesystem are both required to restore a usable library.

- In DBackup, add a PostgreSQL connection to `immich-db:5432`, database
  `immich`, using the DB owner `postgres` and the native DB_PASSWORD from
  Arcane (or a narrower account once actual dump and restore permissions
  are verified). The v5.1.0 DBackup Dockerfile includes the PostgreSQL 19
  client; confirm `docker exec dbackup pg_dump --version` on the host and
  test the connection. Do not publish a database port. Set the local
  destination to the existing `/backups`, i.e. MEDIA_PATH/backups/databases,
  with the established local retention and failure alert policy. Test a real
  backup and restore, including VectorChord/pgvector extensions, before
  trusting this new job. Keep the dump archive, index and metadata together.
- The updated Zerobyte stack mounts `MEDIA_PATH/photos` read-only as `/photos`.
  Add it as a new source and daily OneDrive backup job in the existing
  encrypted repository. Start with the entire photo tree (including hidden
  mount markers). Existing database export coverage under `/backups/databases`
  must include the Immich DBackup artifacts. Preserve existing jobs and
  snapshots. Do not include the live PostgreSQL directory or rebuildable
  caches in blanket /docker backup jobs.
- Schedule DBackup first, verify its fresh successful dump, then back up the
  database export and photo tree via Zerobyte in the existing daily window.
  Allow sufficient time and avoid overlap; independent schedules are not
  transactional. For a known-consistent initial recovery point, stop only
  the Immich server during an approved maintenance window, let PostgreSQL
  and DBackup remain up, dump the database, and then back up the files.
  Keep the service running normally thereafter; database-first ordering
  reduces (but does not eliminate) live-backup consistency risk.
- Immich has automatic native database dumps in /photos/backups. Keep those
  enabled initially until the DBackup restore is proven. After validation,
  use DBackup as the scheduled database authority: disable the native dump
  schedule in the Immich UI and exclude /photos/backups from the photo job
  if desired; do not delete the existing fallback dumps blindly. No second
  cloud service is configured. Monitor OneDrive and SSD capacity, and retain
  a recoverable latest copy of irreplaceable photos.

Recovery test (isolated environment, never overwrite production):

1. Recover the photo tree and the corresponding successful database export
   from OneDrive to separate test locations. Verify sampled original files
   and their checksums where available. Retain the original relative paths
   and hidden .immich markers; never rsync over a live library.
2. Use the same pinned Immich and PostgreSQL images and original database
   name/owner on a fresh database volume. Keep the Immich server stopped
   while using DBackup's PostgreSQL restore into that isolated target; its
   custom-format archive is not directly an Immich native SQL dump.
   Ensure extension privileges and compatibility, then check the restore
   output for errors. For a native fallback dump, follow Immich's own restore
   instructions instead. Test the actual DBackup path before relying on it.
3. Start the test server against the restored photos and database; verify
   users, albums, search, original downloads, videos, and library integrity.
   When using a partial filesystem backup, restore missing derived assets
   using Immich's documented regeneration jobs. Keep recovery credentials
   independently of the server and repository. Recheck before upgrades.

## References

- [Selected upstream release](https://github.com/immich-app/immich/releases/tag/v4.0.1)
- [Release Compose](https://github.com/immich-app/immich/blob/v4.0.1/docker/docker-compose.yml)
- [Requirements](https://docs.immich.app/install/requirements/)
- [Hardware transcoding](https://docs.immich.app/features/hardware-transcoding/)
- [ML acceleration](https://docs.immich.app/features/ml-hardware-acceleration/)
- [Reverse proxy](https://docs.immich.app/administration/reverse-proxy/)
- [Mobile uploads](https://docs.immich.app/features/mobile-backup/)
- [Free Up Space](https://docs.immich.app/features/mobile-app/)
- [Immich recovery](https://docs.immich.app/administration/backup-and-restore/)
- [DBackup PostgreSQL](https://docs.dbackup.app/user-guide/sources/postgresql)
