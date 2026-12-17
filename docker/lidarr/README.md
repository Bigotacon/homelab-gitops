# Lidarr

Music library management. Access https://lidarr.<base-domain> or localhost:8686. Set root folder /data/music and download client paths under /data/downloads. Configure authentication and indexers in the UI. Config persists in DOCKER_BASE_PATH/lidarr/library. Monitor the UI with Uptime Kuma; an in-image health probe has not been verified. [Image documentation](https://docs.linuxserver.io/images/docker-lidarr/).

## Setup
Create proxynet if missing. Copy .env.example to .env only if absent, replace placeholders and create required host directories. Keep real credentials out of Git. From this directory run:

```sh
docker compose --env-file .env.example config --quiet
docker compose up -d
```

Use local development first; configure Arcane after PR approval. No router forwarding is required for web access on LAN/Tailscale. Verify authentication and functionality before production. Back up persistent data before upgrades.
