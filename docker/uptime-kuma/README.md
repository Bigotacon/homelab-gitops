# Uptime Kuma

Uptime Kuma provides service availability monitoring, uptime tracking, and outage notifications.

## Deployment

1. Copy `.env.example` to `.env` if one does not already exist.
2. Configure the environment variables.
3. Ensure the external `proxynet` network exists.
4. Run `docker compose up -d`.

## Access

- Local: http://127.0.0.1:3001
- Development: https://uptime-kuma.dev-picaro-house.duckdns.org

## Dependencies

- Docker Compose
- Traefik for friendly HTTPS access
- External `proxynet` network

## Persistent Data

`${DOCKER_BASE_PATH}/uptime-kuma/data` contains application configuration, monitoring history, and database files.

Use local storage and include this directory in Zerobyte backups.

## Health Check

Uses the health check provided by the upstream Docker image.

## Network

Port 3001 is bound to loopback for local development. Remote web access is routed through Traefik.
