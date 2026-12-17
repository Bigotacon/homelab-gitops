# Beszel

Host monitoring hub and agent. Configure the agent key and enrollment token in the local environment.

Copy `.env.example` to a local `.env` if absent and configure host-specific values. Persistent application data is under `DOCKER_BASE_PATH`.

## Traefik routing

The beszel web interface is routed through the shared external `proxynet` network using HTTPS and the `duckdns` certificate resolver. Set `TRAEFIK_BASE_DOMAIN` to the host environment's domain. Routing is enabled in Compose; `TRAEFIK_ENABLED` is no longer used. Restrict access to trusted users and networks.
