# Aurral

Aurral provides music discovery, playback, playlists, flows and native track downloads.
The pinned image is `ghcr.io/lklynet/aurral:3.4.1`. Its private application
state lives in `/config`; its music paths are mounted separately.

Lidarr remains the owner of the permanent `/data/music` library and album
requests delegated through Aurral's official Lidarr integration. Aurral does
not write into a Lidarr root folder. Aurral-native single-track, playlist and
Flow downloads are verified and moved by Aurral into its own Library folder
at `/data/downloads/music/aurral`. This is a permanent Aurral-managed music
collection, not a temporary download queue. Jellyfin reads both music roots.

## Storage layout

| Host path | Container path | Access | Purpose |
| --- | --- | --- | --- |
| `DOCKER_BASE_PATH/aurral/config` | `/config` | Read/write | Private database, users, settings, keys, jobs and plugins |
| `MEDIA_PATH/music` | `/data/music` | Read-only | Lidarr-managed music |
| `MEDIA_PATH/downloads/music` | `/data/downloads/music` | Read/write | Aurral download staging and Library |
| `MEDIA_PATH/downloads/music/aurral` | `/data/downloads/music/aurral` | Read-only in Jellyfin | Aurral-managed permanent music and playlist files |

Aurral's Library path is set to `/data/downloads/music/aurral` using the
supported `LIBRARY_FOLDER` setting. Configure each Aurral download client to
write completed files under `/data/downloads/music/aurral-incoming` (or another
dedicated staging directory under `/data/downloads/music`). Aurral then moves
verified files into its Library. Do not point download clients at the Library
folder itself, and do not run download cleanup against the Library folder.

Lidarr continues using `/data/music` as its root and its existing
`/data/downloads` mount. Aurral reads the Lidarr library read-only; it never
moves or imports files into Lidarr's root. The two permanent music collections
remain distinct to preserve ownership and avoid two managers modifying the
same files.

## Deploy

Use Docker Compose v2 or newer and the same Docker context as Arcane. Start
Traefik, Jellyfin and Lidarr on external `proxynet` first. Set the shared
`.env` variables in Arcane: `DOCKER_BASE_PATH`, `MEDIA_PATH`, `PUID`,
`PGID`, `TZ` and `TRAEFIK_BASE_DOMAIN`. Paths are absolute Linux host
paths; use the existing numeric UID/GID and `TZ=America/Chicago`.

The storage provisioning script creates the Aurral Library and incoming
directories. Verify the media UUID is mounted at `/mnt/media` before
provisioning. The Aurral config directory must be writable by the container
user. The image manages config ownership; do not recursively change ownership
of either music tree.

Validate from the repository root:

```bash
docker compose --env-file .env -f docker/aurral/docker-compose.yml config --quiet
docker compose --env-file .env -f docker/jellyfin/docker-compose.yml config --quiet
```

In Arcane Git Sync select `main`, `docker/aurral/docker-compose.yml`, and
sync the existing Aurral project. Sync Jellyfin's existing project to add the
read-only mount. Do not create a second managed copy or manually deploy a
parallel Compose project.

## First-run configuration

Complete Aurral's native first-run setup in its web interface and create the
administrator account. No repository bootstrap script is used. Configure:

- **Library folder:** `/data/downloads/music/aurral`.
- **Read-only existing music:** `/data/music`, if it is not already listed.
- **Lidarr:** connect to `http://lidarr:8686`, provide its API key, and verify
  the root folder is `/data/music`. Use the official Lidarr integration for
  artist and album requests.
- **Download clients:** configure only the clients you intend to use. Set
  completed downloads to `/data/downloads/music/aurral-incoming`; verify the
  reported paths are visible at the same paths inside Aurral. Use Remote Path
  Mappings only when the client reports a different path.
- **Jellyfin:** add `/data/downloads/music/aurral` as an additional folder in
  the existing Music library. Keep `/data/music` as the existing folder.
  Both paths are mounted read-only in Jellyfin. Aurral's playlists use paths
  under its Library; keep the matching mount path in Jellyfin.
- **Storage checks:** in Aurral, run Settings > System > Storage checks and
  confirm the Library is writable and the Lidarr folder is readable.

Aurral's native downloads (single tracks, playlist and Flow tracks) are
managed in its own Library. Full albums delegated to Lidarr are downloaded
and imported by Lidarr into `/data/music`. This is intentional: Aurral never
writes into Lidarr's root folder.

## Access and recovery

Production URL: `https://aurral.${TRAEFIK_BASE_DOMAIN}`. Traefik routes the
service over `proxynet` on internal port 3001. No host port or additional
database is required.

Back up `DOCKER_BASE_PATH/aurral/config`, the Aurral Library under
`MEDIA_PATH/downloads/music/aurral`, Lidarr configuration, Jellyfin
configuration and `MEDIA_PATH/music` independently. Restore each to the same
path and ownership with the matching image before upgrades.

References: [Docker setup](https://docs.aurral.org/getting-started/docker/),
[filesystem and mounts](https://docs.aurral.org/getting-started/storage/),
[Lidarr integration](https://docs.aurral.org/integrations/lidarr/),
[Library](https://docs.aurral.org/using/library/).
