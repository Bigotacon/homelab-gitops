# MeTube

[MeTube](https://github.com/alexta69/metube) is a browser-based yt-dlp frontend for downloading authorized media, including your own videos and openly licensed content. It supports queues and periodic channel/playlist subscriptions. Only download content you have permission to download.

- Production (G3): https://metube.picaro-house.duckdns.org
- Development: https://metube.dev-picaro-house.duckdns.org
- Portable URL: `https://metube.<TRAEFIK_BASE_DOMAIN>`
- Arcane Git Sync project: `docker/metube`, branch `main` after approval.

## Lifecycle and networking

Always running with `restart: unless-stopped` so downloads and subscription checks can continue when the browser closes. No Sablier dependency; the service does not stop based on UI inactivity. Docker starts it after reboot unless intentionally stopped. The image provides its own HTTP health check on internal port 8081. No host port is published, avoiding existing 8081 conflicts. Traefik and the external `proxynet` network are required.

The app uses normal host internet egress, not Gluetun; it does not alter or join the existing VPN project. Keep access on trusted LAN/Tailscale paths and do not add router port forwards. MeTube has no login protection in this configuration. HTTPS encrypts traffic but does not authenticate users; restrict access to trusted LAN/Tailscale clients and do not expose the service publicly. Other containers on proxynet can reach the internal port.

The upstream release is pinned by multi-architecture GHCR manifest digest (amd64 and arm64). Update through Dependabot/reviewed PRs, not runtime yt-dlp nightly updates. The container runs with the configured non-root UID/GID, no additional capabilities and no privilege escalation. The Compose configuration sets one concurrent download, with a 2 CPU / 2 GiB ceiling to leave resources for Jellyfin and other services. Private-address downloads and arbitrary yt-dlp UI overrides are disabled.

## Storage and setup

| Host path | Purpose |
| --- | --- |
| `${DOCKER_BASE_PATH}/metube/state` | Persistent queue, history, subscriptions and any uploaded cookies |
| `${MEDIA_PATH}/videos` | Completed video downloads (`/videos`); Jellyfin library |
| `${MEDIA_PATH}/downloads/metube` | Audio-only downloads (`/downloads`); existing download directory |
| `${MEDIA_PATH}/downloads/incomplete/metube` | Temporary downloads (`/incomplete`); not scanned by Jellyfin or Tdarr |

On a new host the bootstrap and storage scripts prepare these directories. On an existing host, first verify the actual mounted media disk and its configured MEDIA_PATH; do not create a fallback folder on the OS disk. With the intended mount verified, create only missing paths and give the non-root PUID/PGID read/write/traverse access. For the usual G3 paths and IDs:

```bash
findmnt --mountpoint /mnt/media
# Continue only if the expected media disk UUID is mounted.
test -d /docker/metube/state || sudo install -d -m 0750 -o 1000 -g 1000 /docker/metube/state
test -d /mnt/media/downloads/metube || sudo install -d -m 0750 -o 1000 -g 1000 /mnt/media/downloads/metube
test -d /mnt/media/videos || sudo install -d -m 0750 -o 1000 -g 1000 /mnt/media/videos
test -d /mnt/media/downloads/incomplete/metube || sudo install -d -m 0750 -o 1000 -g 1000 /mnt/media/downloads/incomplete/metube
```

If the verified MEDIA_PATH is nested, use that path instead. Adjust IDs to the real configured user and do not change permissions recursively on existing data. On development hosts create the equivalent directories on the intended drives. All mounts refuse missing host paths. Provision the new paths before merging if Arcane automatically syncs main. Do not rerun storage setup on an existing host just to create directories.

Keep these media separate from the *arr import folders and Immich. Jellyfin can index the completed videos directly using the [separate library](../jellyfin/README.md#downloaded-video-library). Tdarr has an isolated optional mount; do not enable processing by default. Audio-only downloads stay outside Jellyfin's music library. With the current 500 GB SSD, check available disk space and avoid accidentally queuing large collections. App state is eligible for encrypted Zerobyte backup; include the state directory, verify restores, and restrict access because it may contain sensitive cookies. Downloads are optional backup data, not automatically included in the state backup.

## Existing downloads and migration

Before approving the merge, pause subscriptions and drain the queue (finish or explicitly cancel incomplete items), stop MeTube through Arcane, and back up its state. Pause Tdarr workers and schedule Jellyfin recreation between streams. Check ownership, mount identity and disk space before creating the paths above.

Review existing files in `MEDIA_PATH/downloads/metube` against completed MeTube entries. Move only confirmed complete videos and their associated subtitles/thumbnails/sidecars into `MEDIA_PATH/videos`, preserving relative paths and filenames. Leave audio-only downloads, partial files, unknown files and state records untouched. Do not overwrite existing destinations or move a partial download into the library. MeTube records completed filenames relative to the download root; after sync, verify old video and audio history links and subscription destination folders before resuming. Older unfinished items may need requeueing explicitly; do not assume they resume from the former directory. No automated migration or history rewrite is performed.

After sync, test a small authorized video and an audio-only download. Verify completed files reach their respective directories and temporary files stay in the incomplete directory. Separate bind mounts can require a copy during finalization; check the completed download before playback or optimization. Confirm Jellyfin can see the video, audio and partial downloads remain excluded, and MeTube history remains accessible. Resume subscriptions only after these checks. For rollback, quiesce MeTube and move confirmed migrated videos back to their previous relative locations without overwriting files before restoring the prior Compose mapping; keep the state backup.

## Deployment

Supply only the shared host variables in Arcane, as listed in `.env.example`; no service-specific secret or variable is required.

Use Arcane Git Sync after review and merge, not a second manually deployed instance. For local development only:

```bash
cd docker/metube
umask 077
test -e .env || cp .env.example .env
# Set host variables in the ignored .env.
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

After deployment, verify container health, HTTPS access from the trusted network, and test a small authorized download. Verify the output is on the intended SSD and state survives a container restart. Test subscriptions if needed. Monitor container health in Arcane/Beszel; for Uptime Kuma, use an HTTPS monitor from the trusted network. No monitor or backup job is created by this Compose project.
