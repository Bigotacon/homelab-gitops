# Jellyfin

Media streaming server on the shared `proxynet` network. Traefik continues to serve
`https://jellyfin.<TRAEFIK_BASE_DOMAIN>` with TLS.

## Direct access from the home LAN

HTTP port 8096 is a deliberate exception to the Traefik-only web interface
pattern for TV and other trusted local clients that need direct IPv4 access.

Before merging/deploying, verify the G3's effective Arcane environment sets
`HOST_LAN_IP` to its reserved private LAN IPv4 (not an all-interface address).
Reuse the existing host-scoped value; avoid conflicting project overrides.
For local-only development use `127.0.0.1` as in the example.

Connect to `http://<HOST_LAN_IP>:8096`. A literal IPv4 address does not require
DNS. Direct access is HTTP, not HTTPS. Keep remote access on the existing
HTTPS/Tailscale path. Do not forward TCP 8096 on the internet gateway or expose
it via UPnP; check Docker-aware firewall and router settings and restrict
untrusted routed networks. A private IP bind alone is not source-subnet
access control.

The host mapping moves from loopback to the selected IPv4. Before deploying,
check any host-local monitors or integrations using `127.0.0.1:8096`; use the
LAN IP or existing HTTPS route instead. Container health and internal port
are unchanged. This change does not repair friendly hostname resolution.

## Deployment and verification

- Use the existing Arcane Jellyfin project after review and merge. The port
  change requires recreation and briefly interrupts streams.
- Validate from this directory with
  `docker compose --env-file .env.example -f docker-compose.yml config --quiet`.
- On G3 check container health and `docker port jellyfin 8096/tcp` for the
  intended binding.
- From a different home LAN device without Tailscale, test
  `curl -fsS --max-time 10 http://<HOST_LAN_IP>:8096/System/Info/Public`
  (substitute the actual IP), then connect and play media on the TV.
- Verify the existing friendly HTTPS endpoint from both LAN and Tailscale,
  and confirm existing integrations and monitoring work.
- Roll back with a reviewed Git revert and Arcane redeployment; direct HTTP
  returns to loopback-only.

Persistent configuration and media mounts are unchanged. Never remove
volumes or modify library paths to apply this change.
