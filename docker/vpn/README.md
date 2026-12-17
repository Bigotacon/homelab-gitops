# VPN project

Deploy Gluetun, qBittorrent and slskd together using native Compose include (Compose 2.20.3 or newer). Each service retains its own Compose file. Configure only this project in Arcane; do not deploy the included files independently.

Copy .env.example to .env if absent and populate all values from the existing service environments. Keep secrets out of Git. The parent environment takes precedence over included local defaults. Keep VPN_INPUT_PORTS empty for no VPN peer forwarding.

Before first deployment, create proxynet if absent, ensure /dev/net/tun exists, and provision persistent directories using your actual host paths and UID/GID. For the default Linux paths and UID/GID 1000:

```bash
sudo mkdir -p /docker/gluetun /docker/qbittorrent/config /docker/slskd /mnt/media/downloads/music /mnt/media/downloads/incomplete/slskd
sudo chown -R 1000:1000 /docker/qbittorrent/config /docker/slskd /mnt/media/downloads/music /mnt/media/downloads/incomplete/slskd
```

For migration from independent projects, pause downloads, disable their Arcane syncs if configured, validate the new configuration with docker compose config -q from this directory, and verify existing bind mounts match the new environment. Remove only the three old containers (not volumes or host directories) with docker rm -f qbittorrent slskd gluetun. Then run docker compose up -d --wait. Do not run this migration on a production host without approval.

See the [slskd permission troubleshooting guide](slskd/README.md#first-installation-and-permission-troubleshooting) for manual recovery.

Temporary feature-branch acceptance test: pause downloads and disable competing Git Sync operations, then run `bash test-vpn.sh` on the development host. It performs project-wide recreation and restart checks, and attempts recovery on failure. Run `bash test-vpn.sh --check` for read-only checks after Arcane redeployment. Remove the script before merging. Never run targeted Gluetun recreation; use project-wide `docker compose up -d --force-recreate --wait`. Configure Arcane to sync the entire VPN directory and recreate all three containers; verify actual behavior before production. Kill-switch checks are sampled, not proof against every possible leak.

UI ports remain loopback-only on Gluetun; Traefik routes both UIs. No router forwarding required.
