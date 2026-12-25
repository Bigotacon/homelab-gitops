# slskd

This service is an included component of the [VPN project](../README.md). Deploy and configure it through that project, not independently. Its image and service-specific settings remain in this directory.

Access localhost:5030 or the configured Traefik hostname. Configure separate Soulseek and UI credentials. Persistent data: DOCKER_BASE_PATH/slskd. Writable download directories are required.

## API access for Soularr

slskd 0.26.2 supports the native `SLSKD_API_KEY` environment variable ([versioned documentation](https://github.com/slskd/slskd/blob/0.26.2/docs/config.md#api-keys)). Leave it empty if no API integration is needed. For Soularr, generate a private key with `openssl rand -hex 32` and set `SLSKD_API_KEY` in the **VPN** Arcane project to `role=ReadWrite;YOUR_RANDOM_KEY` (replace the placeholder). The role prefix prevents the primary key from defaulting to administrator access. Copy only the random key, not the role prefix, into Soularr's `config.ini`. Use the internal address `http://gluetun:5030` on the trusted Docker network; use TLS for external access. Keep authentication enabled and never commit the key.

After saving the environment and syncing the approved change, deploy the VPN project through Arcane during a suitable maintenance window. This environment change requires slskd to be recreated. Verify Gluetun and its dependents are healthy, share the VPN network namespace, and that Soularr can authenticate. Existing named API keys in `slskd.yml` need not be changed.

## Bandwidth limits

The VPN project sets native slskd global transfer limits: `SLSKD_DOWNLOAD_SPEED_LIMIT` defaults to 12207 KiB/s (100 Mbps), `SLSKD_UPLOAD_SPEED_LIMIT` defaults to 122 KiB/s (1 Mbps), and `SLSKD_UPLOAD_SLOTS` defaults to 1. Unset or empty variables use these defaults. Override with positive integers in the VPN project environment in Arcane if needed. No Web UI configuration is required. Recreate slskd through the VPN project to apply changes and verify effective settings and transfer rates. These limits do not cap qBittorrent or total VPN traffic.

## First installation and permission troubleshooting

slskd runs as the configured PUID:PGID. Verify the disk UUID and `MEDIA_PATH`
using the [G3 storage guide](../../../README.md#5-prepare-and-verify-external-media).
Check access to `${DOCKER_BASE_PATH}/slskd`, `${MEDIA_PATH}/downloads/music` and
`${MEDIA_PATH}/downloads/incomplete/slskd`. The G3 scripts prepare these paths.
If correcting permissions, stop the VPN project first and restrict changes to
the affected directories. Do not change ownership recursively across shared media.

If slskd reports that /app is owned by root or that download directories are missing, inspect the actual bind mounts:

```bash
docker inspect slskd --format '{{range .Mounts}}{{println .Source "->" .Destination}}{{end}}'
```

After correcting the host directories, run from docker/vpn:

```bash
docker compose --env-file ../../.env --env-file .env up -d --wait
docker compose --env-file ../../.env --env-file .env logs --tail 30 slskd
```

Check that slskd starts and connects to Soulseek. On Windows-backed mounts, Linux ownership changes may not behave as expected; these instructions were verified for the WSL Linux filesystem, not Windows NTFS mounts.
