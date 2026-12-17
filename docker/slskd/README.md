# slskd

This service is an included component of the [VPN project](../vpn/README.md). Deploy and configure it through that project, not independently. Its image and service-specific settings remain in this directory.

Access localhost:5030 or the configured Traefik hostname. Configure separate Soulseek and UI credentials. Persistent data: DOCKER_BASE_PATH/slskd. Writable download directories are required.

## First installation and permission troubleshooting

slskd runs as the configured PUID:PGID, not root. Before starting the VPN project, create its writable directories on the Docker host. For the default Linux paths and UID/GID 1000:

```bash
sudo mkdir -p /docker/slskd /mnt/media/downloads/music /mnt/media/downloads/incomplete/slskd
sudo chown -R 1000:1000 /docker/slskd /mnt/media/downloads/music /mnt/media/downloads/incomplete/slskd
```

Use the actual DOCKER_BASE_PATH, MEDIA_PATH, PUID and PGID from the VPN project's environment. On an existing installation, stop slskd from the VPN project before changing ownership. Do not recursively change ownership of the entire shared media tree.

If slskd reports that /app is owned by root or that download directories are missing, inspect the actual bind mounts:

```bash
docker inspect slskd --format '{{range .Mounts}}{{println .Source "->" .Destination}}{{end}}'
```

After correcting the host directories, run from docker/vpn:

```bash
docker compose up -d slskd
docker compose logs --tail 30 slskd
```

Check that slskd starts and connects to Soulseek. On Windows-backed mounts, Linux ownership changes may not behave as expected; these instructions were verified for the WSL Linux filesystem, not Windows NTFS mounts.
