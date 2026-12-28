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

## Private health monitoring

The dedicated `/ping` entry point listens on container port 8080. The host
port defaults to loopback; for remote Uptime Kuma monitoring set
the shared `HOST_LAN_IP` in each host's Arcane scope to its reserved private
LAN IPv4 address. Check for project-specific values that override the scope. Never use `0.0.0.0` or a public address, and do not forward port 8080
on the router. Restrict TCP 8080 to trusted monitoring sources using the host’s
Docker-aware firewall policy; ordinary UFW input rules alone may not restrict
Docker-published ports. Verify port availability before redeployment.
The dashboard and administrative API remain disabled.

From the monitoring host, verify `curl --fail http://<host-lan-ip>:8080/ping`
returns HTTP 200 and `OK`, then verify the existing HTTPS routes and Docker
health status. Configure Kuma HTTP monitors for that URL. Roll back by reverting
the change and syncing/redeploying the previous configuration. Keep
`HOST_LAN_IP` for other projects that use it.

## On-demand applications

The pinned Sablier plugin requires Traefik v3.8+. Traefik owns the internal
`sablier-control` network; only the standalone [Sablier service](../sablier/)
joins it on hosts where on-demand workloads are enabled. Deploy Traefik first
with Sync Files enabled and verify existing routes and plugin loading before
starting Sablier. The plugin is loaded on both hosts, even where unused.
Keep the network until Sablier is disconnected. No Sablier API port is exposed.
