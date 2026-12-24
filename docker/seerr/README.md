# Seerr

Media request management. Configure media server and automation integrations in the UI.

Copy `.env.example` to a local `.env` if absent and configure host-specific values. Persistent application data is in the Docker named volume `seerr-config`, mounted at `/app/config`.

## Traefik routing

The seerr web interface is routed through the shared external `proxynet` network using HTTPS and the `duckdns` certificate resolver. Set `TRAEFIK_BASE_DOMAIN` to the host environment's domain. Routing is enabled in Compose; `TRAEFIK_ENABLED` is no longer used. Restrict access to trusted users and networks.

## Storage migration and backup

Fresh deployments use Docker volume initialization. Verify that Seerr starts healthy without manual permission changes. Existing configuration under `${DOCKER_BASE_PATH}/seerr/config` is not automatically migrated. Retain the old directory for rollback; migrate its contents offline if existing settings are needed. Configure Zerobyte to back up the named volume before relying on it. Do not remove the volume when recreating the project unless a data reset is intended.
