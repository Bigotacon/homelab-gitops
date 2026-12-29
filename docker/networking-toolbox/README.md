# Networking Toolbox

[Upstream](https://github.com/Lissy93/networking-toolbox) · [Reference stack](https://github.com/locus313/homelab-gitops/tree/main/docker/networking-toolbox)

Check subnet calculations, DNS answers and certificate details. The image supplies a health check for /health on port 3000.

- Development (Docker Desktop/WSL) — https://networking-toolbox.dev-picaro-house.duckdns.org
- G3 — https://networking-toolbox.picaro-house.duckdns.org
- Portable — `https://networking-toolbox.${TRAEFIK_BASE_DOMAIN}`

## Setup after approval

Use the existing Traefik, DuckDNS TLS resolver and external proxynet. In Arcane Git Sync select main and `docker/networking-toolbox/docker-compose.yml`. Run continuously, independent of Sablier. Supply all example variables through private environment settings. Use the appropriate base domain and a comma-separated list of trusted administrator LAN or Tailscale client CIDRs (prefer /32). Verify the source address Traefik sees before allowing a routed client. Never allow a shared gateway just to fix a 403.

Generate a distinct bcrypt entry interactively with `htpasswd -nB admin`. Store the entire username and hash privately, single-quoted in a Compose env file to preserve dollar signs. Keep real values out of Git. Docker label readers can see the hash. For local validation from this folder use `docker compose --env-file ../../.env --env-file .env config --quiet` with private values.

## Verification

Confirm denied clients receive 403, allowed clients without credentials receive 401 and authenticated clients load over HTTPS on desktop and mobile. No host port is published. Trusted containers on proxynet can reach the backend directly, so keep untrusted workloads off this network.

Check 192.0.2.0/24 subnet math locally. Compare DNS results for an owned hostname with direct AdGuard queries on Pi and G3 and inspect a Traefik certificate where supported. Check browser network requests for the resolver or API used. Server requests originate from the container and external resolvers may miss split DNS. Never submit private names to external providers. Treat server-side requests as capable of reaching internal targets. Keep administrator-only access, review egress and request limits before widening access, and do not grant raw socket privileges for unsupported checks.

Use Beszel for resource trends. From an allowed Uptime Kuma source check HTTPS for the expected 401 without storing admin credentials. Alert on failures only and verify container health separately. No server data volumes or Zerobyte job are required. Browser data is outside server backups. To roll back, stop the approved Arcane project and revert the onboarding PR through review before syncing main.
