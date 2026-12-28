# Beszel

Host monitoring hub. The [agent](../beszel-agent/) is an independent optional deployment. Do not deploy it until enrolled.

Copy `.env.example` to a local `.env` if absent and configure host-specific values. Persistent application data is under `DOCKER_BASE_PATH`.

## Traefik routing

The beszel web interface is routed through the shared external `proxynet` network using HTTPS and the `duckdns` certificate resolver. Set `TRAEFIK_BASE_DOMAIN` to the host environment's domain. Routing is enabled in Compose; `TRAEFIK_ENABLED` is no longer used. Restrict access to trusted users and networks.

## On-demand services

Keep host metrics enabled, but do not configure stopped-container alerts or
automated restart rules for Webtop and other Sablier-managed workloads. An
intentional stop is normal; monitor Sablier as always-on infrastructure.
