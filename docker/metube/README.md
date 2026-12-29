# MeTube

[MeTube](https://github.com/alexta69/metube) is a browser-based yt-dlp frontend for downloading authorized media, including your own videos and openly licensed content. It supports queues and periodic channel/playlist subscriptions. Only download content you have permission to download.

- Production (G3): https://metube.picaro-house.duckdns.org
- Development: https://metube.dev-picaro-house.duckdns.org
- Portable URL: `https://metube.<TRAEFIK_BASE_DOMAIN>`
- Arcane Git Sync project: `docker/metube`, branch `main` after approval.

## Lifecycle and networking

Always running with `restart: unless-stopped` so downloads and subscription checks can continue when the browser closes. No Sablier dependency; the service does not stop based on UI inactivity. Docker starts it after reboot unless intentionally stopped. The image provides its own HTTP health check on internal port 8081. No host port is published, avoiding existing 8081 conflicts. Traefik and the external `proxynet` network are required.

The app uses normal host internet egress, not Gluetun; it does not alter or join the existing VPN project. Keep access on trusted LAN/Tailscale paths and do not add router port forwards. MeTube does not provide its own login, so the entire routed site uses Traefik BasicAuth over HTTPS. Other containers on proxynet can still reach the internal port; the middleware protects routed requests, not direct container-to-container traffic.

The upstream release is pinned by multi-architecture GHCR manifest digest (amd64 and arm64). Update through Dependabot/reviewed PRs, not runtime yt-dlp nightly updates. The container runs with the configured non-root UID/GID, no additional capabilities and no privilege escalation. The default is one concurrent download, with a 2 CPU / 2 GiB ceiling to leave resources for Jellyfin and other services. Private-address downloads and arbitrary yt-dlp UI overrides are disabled.

## Storage and setup

| Host path | Purpose |
| --- | --- |
| `${DOCKER_BASE_PATH}/metube/state` | Persistent queue, history, subscriptions and any uploaded cookies |
| `${MEDIA_PATH}/downloads/metube` | Finished video/audio files and partial downloads |

On a new host the bootstrap and storage scripts prepare these directories. On an existing host, first verify the actual mounted media disk and its configured MEDIA_PATH; do not create a fallback folder on the OS disk. With the intended mount verified, create only the two missing paths and give the non-root PUID/PGID read/write/traverse access. For the usual G3 paths and IDs:

```bash
findmnt --mountpoint /mnt/media
# Continue only if the expected media disk UUID is mounted.
test -d /docker/metube/state || sudo install -d -m 0750 -o 1000 -g 1000 /docker/metube/state
test -d /mnt/media/downloads/metube || sudo install -d -m 0750 -o 1000 -g 1000 /mnt/media/downloads/metube
```

If the verified MEDIA_PATH is nested, use that path instead. Adjust IDs to the real configured user and do not change permissions recursively on existing data. On development hosts create the equivalent directories on the intended drives. Both mounts refuse missing host paths.

Keep media separate from Jellyfin and the *arr import folders; no automatic library import. With the current 500 GB SSD, check available disk space and avoid accidentally queuing large collections. App state is eligible for encrypted Zerobyte backup; include the state directory, verify restores, and restrict access because it may contain sensitive cookies. Downloads are optional backup data, not automatically included in the state backup.

## Authentication and deployment

Supply the shared variables and `METUBE_BASIC_AUTH_USERS` in Arcane. Generate a new password hash locally using `htpasswd -nB <username>` (interactive password prompt; available in apache2-utils on Ubuntu). The value must be the entire username:hash line, not the plaintext password. For a local ignored .env, put that line in single quotes so Compose preserves dollar signs. When using Arcane's environment editor, provide the literal value and verify that the effective Traefik label contains the original hash, not an interpolated or doubled form; never publish the hash. Hashes in Docker labels are visible to users with Docker inspection privileges.

`METUBE_MAX_CONCURRENT_DOWNLOADS` defaults to 1. The example authentication placeholder is only for CI and must be replaced.

Use Arcane Git Sync after review and merge, not a second manually deployed instance. For local development only:

```bash
cd docker/metube
umask 077
test -e .env || cp .env.example .env
# Set host variables and a real authentication hash in the ignored .env.
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

After deployment, verify container health, HTTPS and an unauthenticated HTTP 401, then sign in and test a small authorized download. Verify the output is on the intended SSD and state survives a container restart. Test subscriptions if needed. Monitor container health in Arcane/Beszel; for Uptime Kuma, either use an authenticated HTTPS monitor with private credentials or explicitly expect 401 to check the auth front door (the latter does not test the backend). No monitor or backup job is created by this Compose project.
