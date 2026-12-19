# FlareSolverr

Optional browser service for authorized Prowlarr sources. Leave this standalone
project stopped unless needed. Prowlarr starts independently.

**Before deployment**, review [upstream issue 1813](https://github.com/FlareSolverr/FlareSolverr/issues/1813)
about vulnerable browser components in v3.5.2. Prefer a patched stable image
and verify its digest before enabling the service.

## Access and setup

Both development and production use `http://flaresolverr:8191` from containers
on the existing external `proxynet` network. The API is unauthenticated.
All peers on that network can reach it. Traefik is disabled and no host port
is published. No database or persistent host directory is required.

Set `TZ` to `America/Chicago` in the project environment. Validate from this directory with
`docker compose --env-file .env.example -f docker-compose.yml config --quiet`.
After approval, manage this directory as its own Arcane project.

## Prowlarr

1. Under Settings → Indexers → Indexer Proxies, add FlareSolverr.
2. Set Host to `http://flaresolverr:8191` without a path. Add a dedicated
   tag such as `flaresolverr`, then test and save.
3. Apply the same tag only to indexers that permit automated access.
   Test each indexer separately. Remove the proxy assignment before stopping the service.

Prowlarr invokes the proxy for detected challenges on matching indexers.
A healthy `/health` endpoint confirms API availability only. Challenge changes,
interactive CAPTCHAs and login requirements can prevent access. Respect rate
limits and cooldowns. This service does not resolve HTTP 429 throttling.

Chromium needs CPU and memory for each active browser. Concurrent requests
can exhaust RAM. Start with one indexer and monitor peak use with
`docker stats flaresolverr` before adding more.

See the [upstream guide](https://github.com/FlareSolverr/FlareSolverr/tree/v3.5.2)
and [Prowlarr settings](https://wiki.servarr.com/prowlarr/settings).
