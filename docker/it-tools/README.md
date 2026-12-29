# IT-Tools

[Upstream](https://github.com/CorentinTh/it-tools) · [Reference stack](https://github.com/locus313/homelab-gitops/tree/main/docker/it-tools)

Format JSON, encode Base64, hash sample text and generate UUIDs in the browser. The nginx Alpine container checks / on port 80 using wget.

- Development (Docker Desktop/WSL) — https://it-tools.dev-picaro-house.duckdns.org
- G3 — https://it-tools.picaro-house.duckdns.org
- Portable — `https://it-tools.${TRAEFIK_BASE_DOMAIN}`

## Setup after approval

Use the existing Traefik, DuckDNS TLS resolver and external proxynet. In Arcane Git Sync select main and `docker/it-tools/docker-compose.yml`. Run continuously, independent of Sablier. Supply `TZ` and `TRAEFIK_BASE_DOMAIN` through the existing Arcane environment settings. Set the appropriate base domain. No application-specific credentials or IP allowlist variables are required. If upgrading an existing project, remove the obsolete application-specific `AUTH_USERS` and `ALLOWED_IPS` settings from Arcane.

For local validation from this folder use `docker compose --env-file ../../.env --env-file .env config --quiet`.

**Access:** This service has no application login or dedicated Traefik authentication or IP allowlist. HTTPS provides encryption, not access control. Keep the route reachable only through trusted LAN/VPN access and verify existing network restrictions before deployment. Do not expose this route to the public internet.

## Verification

Confirm the UI loads over HTTPS on desktop and mobile from trusted networks and that unauthorized networks cannot reach it. No host port is published. Trusted containers on proxynet can reach the backend directly, so keep untrusted workloads off this network.

Use synthetic JSON and a Base64 round trip, hash sample text and generate a UUID. Inspect browser network activity for input transmission, then repeat with the loaded page offline. Check local storage for retained preferences and clear site data on shared devices. Avoid secrets and external integrations until data handling has been verified.

Use Beszel for resource trends. From a trusted Uptime Kuma source check HTTPS for a successful response (HTTP 2xx). Alert on failures only and verify container health separately. No server data volumes or Zerobyte job are required. Browser data is outside server backups. To roll back, stop the approved Arcane project and revert the onboarding PR through review before syncing main.
