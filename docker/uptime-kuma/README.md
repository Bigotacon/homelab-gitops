# Uptime Kuma

Service availability and endpoint monitoring.

## Configuration

Persistent storage is `${DOCKER_BASE_PATH}/uptime-kuma`.
Shared settings (`DOCKER_BASE_PATH`, `TZ`, and `TRAEFIK_BASE_DOMAIN`) are supplied by the root .env or Arcane environment. No application-specific variables are required. The example file provides standalone validation values; do not override host-specific shared values with example placeholders.
Existing installations using a custom KUMA_DATA_PATH must verify the new path matches their existing data before deployment.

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

## On-demand workloads

Do not create URL monitors for Webtop or other Sablier-managed applications:
probes can wake them or keep them running. Monitor always-on infrastructure
instead. A stopped on-demand container is expected, not a service outage.
