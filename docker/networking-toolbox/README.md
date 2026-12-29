# Networking Toolbox

[Upstream](https://github.com/Lissy93/networking-toolbox) · [Reference stack](https://github.com/locus313/homelab-gitops/tree/main/docker/networking-toolbox)

Check subnet calculations, DNS answers and certificate details. The image supplies a health check for /health on port 3000.

- Development (Docker Desktop/WSL) — https://networking-toolbox.dev-picaro-house.duckdns.org
- G3 — https://networking-toolbox.picaro-house.duckdns.org
- Portable — `https://networking-toolbox.${TRAEFIK_BASE_DOMAIN}`

## Setup after approval

Use the existing Traefik, DuckDNS TLS resolver and external proxynet. In Arcane Git Sync select main and `docker/networking-toolbox/docker-compose.yml`. Run continuously, independent of Sablier. Supply `TZ` and `TRAEFIK_BASE_DOMAIN` through the existing Arcane environment settings. Set the appropriate base domain. No application-specific credentials or IP allowlist variables are required. If upgrading an existing project, remove the obsolete application-specific `AUTH_USERS` and `ALLOWED_IPS` settings from Arcane.

For local validation from this folder use `docker compose --env-file ../../.env --env-file .env config --quiet`.

**Access:** This service has no application login or dedicated Traefik authentication or IP allowlist. HTTPS provides encryption, not access control. Keep the route reachable only through trusted LAN/VPN access and verify existing network restrictions before deployment. Do not expose this route to the public internet.

## Verification

Confirm the UI loads over HTTPS on desktop and mobile from trusted networks and that unauthorized networks cannot reach it. No host port is published. Trusted containers on proxynet can reach the backend directly, so keep untrusted workloads off this network.

Check 192.0.2.0/24 subnet math locally. Compare DNS results for an owned hostname with direct AdGuard queries on Pi and G3 and inspect a Traefik certificate where supported. Check browser network requests for the resolver or API used. Server requests originate from the container and external resolvers may miss split DNS. Never submit private names to external providers. Treat server-side requests as capable of reaching internal targets. Keep administrator-only access, review egress and request limits before widening access, and do not grant raw socket privileges for unsupported checks.

Use Beszel for resource trends. From a trusted Uptime Kuma source check HTTPS for a successful response (HTTP 2xx). Alert on failures only and verify container health separately. No server data volumes or Zerobyte job are required. Browser data is outside server backups. To roll back, stop the approved Arcane project and revert the onboarding PR through review before syncing main.
