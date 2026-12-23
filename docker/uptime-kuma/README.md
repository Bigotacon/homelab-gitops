# Uptime Kuma

Service availability and endpoint monitoring.

## Configuration

Configure persistent storage using .env.example.
Shared settings are supplied by the root .env.

Docker creates the configured application data directory on first deployment.
No manual directory creation is required for a fresh installation.

## Deployment

From this directory:

    docker compose --env-file ../../.env --env-file .env config -q
    docker compose --env-file ../../.env --env-file .env up -d

For an existing installation, verify Compose project
ownership and storage before applying changes.

## Access

- Local: http://127.0.0.1:3001
- Traefik: https://uptime-kuma.example.duckdns.org

Replace example.duckdns.org with TRAEFIK_BASE_DOMAIN.

Configure monitors through the web interface.
Back up application data before upgrades.
