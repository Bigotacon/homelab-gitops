# VPN project

Deploy Gluetun, qBittorrent and slskd together using native Compose include (Compose 2.20.3 or newer). Each service retains its own Compose file. Configure only this project in Arcane; do not deploy the included files independently.

Copy .env.example to .env if absent and populate all values from the existing service environments. Keep secrets out of Git. The parent environment takes precedence over included local defaults. Keep VPN_INPUT_PORTS empty for no VPN peer forwarding.

The G3 provisioning scripts prepare the default host directories. Before deploying,
verify `proxynet`, `/dev/net/tun` and the mounted media UUID. Set `MEDIA_PATH` to the
storage script's exact output. Check that the configured UID/GID can write to
`downloads/music` and `downloads/incomplete/slskd` under that path. On WSL, prepare
the same directories on the intended drive. See [storage setup](../../README.md#5-prepare-and-verify-external-media).

For migration from independent projects, pause downloads, disable their Arcane syncs if configured, validate the new configuration with docker compose config -q from this directory, and verify existing bind mounts match the new environment. Remove only the three old containers (not volumes or host directories) with docker rm -f qbittorrent slskd gluetun. Then run docker compose up -d --wait. Do not run this migration on a production host without approval.

See the [slskd permission troubleshooting guide](slskd/README.md#first-installation-and-permission-troubleshooting) for manual recovery.

Never run targeted Gluetun recreation; use project-wide `docker compose up -d --force-recreate --wait`. Configure Arcane to sync the entire VPN directory and recreate all three containers; verify actual behavior before production.

UI ports remain loopback-only on Gluetun; Traefik routes both UIs. No router forwarding required.
