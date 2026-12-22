# Traefik

Run one independent reverse proxy on each Docker host. Both Arcane Git Syncs use
`docker/traefik/docker-compose.yml` on `main`, with **Sync Files** enabled so
`config/traefik.yaml` is included. Use a distinct sync name for each host and
select its own agent. Link an existing project rather than creating a duplicate
on a host already running Traefik.

## Environment and prerequisites

- Docker and the external bridge network `proxynet` must exist on each host.
- Ports 80 and 443 must be available on the host before the first deployment.
- Set `DOCKER_BASE_PATH`, `TZ`, and `DUCKDNS_TOKEN` in Arcane for the
  target agent, or use the project's environment settings. Keep the token out
  of Git and inject it only into Traefik, not every container.
- Set `TRAEFIK_BASE_DOMAIN` for routed **application** projects on each host,
  for example `example.duckdns.org` and `secondary-example.duckdns.org`.
  Use distinct registered DuckDNS names for independent certificate renewal.
  Agent-scoped variables can be reused by projects where supported by the
  installed Arcane version. Existing project-specific environment values may
  override shared values; check them before deploying.
- Both local DNS resolvers should resolve service names to the appropriate
  host. For remote use, ensure Tailscale DNS and routes reach the corresponding
  host. Do not add public port forwarding for private services.

## Deployment

Use the same Compose and static configuration on both hosts. Traefik discovers
only containers on its own Docker host; no cross-host AdGuard proxy is needed.
The Traefik dashboard remains disabled.

Persistent certificate and log directories are under
`${DOCKER_BASE_PATH}/traefik/` on each host. Each instance manages its own
certificate storage; do not share or overwrite the other instance's ACME file.

For development, use the development domain in the routed application's
environment and access `https://<service>.<development-domain>`. For production,
use `https://<service>.<host-base-domain>`.

Validate before deploying:

```sh
docker compose --env-file .env.example -f docker-compose.yml config --quiet
```

Sync files without redeploying an existing production Traefik first. Deploy the
secondary proxy and verify application HTTPS and DNS resolution before
redeploying the primary. Preserve direct DNS service and existing persistent
data; no DHCP cutover is part of this change.
