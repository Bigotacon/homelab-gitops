# VPN project

Deploy Gluetun, qBittorrent and slskd together using native Compose include (Compose 2.20.3 or newer). Each service retains its own Compose file. Configure only this project in Arcane; do not deploy the included files independently.

Copy .env.example to .env if absent and populate all values from the existing service environments. Keep secrets out of Git. The parent environment takes precedence over included local defaults. Keep VPN_INPUT_PORTS empty for no VPN peer forwarding.

Before first deployment, create proxynet if absent, ensure /dev/net/tun exists, and provision persistent directories using your actual host paths and UID/GID. For the default Linux paths and UID/GID 1000:

```bash
sudo mkdir -p /docker/gluetun /docker/qbittorrent/config /docker/slskd /mnt/media/downloads/music /mnt/media/downloads/incomplete/slskd
sudo chown -R 1000:1000 /docker/qbittorrent/config /docker/slskd /mnt/media/downloads/music /mnt/media/downloads/incomplete/slskd
```

For migration from independent projects, pause downloads, disable their Arcane syncs if configured, validate the new configuration with docker compose config -q from this directory, and verify existing bind mounts match the new environment. Remove only the three old containers (not volumes or host directories) with docker rm -f qbittorrent slskd gluetun. Then run docker compose up -d --wait. Do not run this migration on a production host without approval.

See the [slskd permission troubleshooting guide](../slskd/README.md#first-installation-and-permission-troubleshooting) for manual recovery.

Temporary feature-branch acceptance test (remove before merging to main): run bash test-vpn.sh for read-only smoke checks (uses the already cached temporary curlimages/curl image). With downloads paused, bash test-vpn.sh --recovery also restarts and recreates Gluetun using Compose and checks automatic recovery. No test framework or permanent test container is installed. A failure stops the test; recover with docker compose up -d --force-recreate --wait. The test checks matching egress, not a full kill-switch test. Unexpected daemon-level restarts and Arcane include support still need verification.

UI ports remain loopback-only on Gluetun; Traefik routes both UIs. No router forwarding required.
