# IT-Tools

[Upstream](https://github.com/CorentinTh/it-tools) · [Reference stack](https://github.com/locus313/homelab-gitops/tree/main/docker/it-tools)

Format JSON, encode Base64, hash sample text and generate UUIDs in the browser. The nginx Alpine container checks / on port 80 using wget.

- Development (Docker Desktop/WSL) — https://it-tools.dev-picaro-house.duckdns.org
- G3 — https://it-tools.picaro-house.duckdns.org
- Portable — `https://it-tools.${TRAEFIK_BASE_DOMAIN}`

## Setup after approval

Use the existing Traefik, DuckDNS TLS resolver and external proxynet. In Arcane Git Sync select main and `docker/it-tools/docker-compose.yml`. Run continuously, independent of Sablier. Supply all example variables through private environment settings. Use the appropriate base domain and a comma-separated list of trusted administrator LAN or Tailscale client CIDRs (prefer /32). Verify the source address Traefik sees before allowing a routed client. Never allow a shared gateway just to fix a 403.

Generate a distinct bcrypt entry interactively with `htpasswd -nB admin`. Store the entire username and hash privately, single-quoted in a Compose env file to preserve dollar signs. Keep real values out of Git. Docker label readers can see the hash. For local validation from this folder use `docker compose --env-file ../../.env --env-file .env config --quiet` with private values.

## Verification

Confirm denied clients receive 403, allowed clients without credentials receive 401 and authenticated clients load over HTTPS on desktop and mobile. No host port is published. Trusted containers on proxynet can reach the backend directly, so keep untrusted workloads off this network.

Use synthetic JSON and a Base64 round trip, hash sample text and generate a UUID. Inspect browser network activity for input transmission, then repeat with the loaded page offline. Check local storage for retained preferences and clear site data on shared devices. Avoid secrets and external integrations until data handling has been verified.

Use Beszel for resource trends. From an allowed Uptime Kuma source check HTTPS for the expected 401 without storing admin credentials. Alert on failures only and verify container health separately. No server data volumes or Zerobyte job are required. Browser data is outside server backups. To roll back, stop the approved Arcane project and revert the onboarding PR through review before syncing main.
