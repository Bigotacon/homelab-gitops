# Maintainerr

Review media retention using Jellyfin favorites and watch history, Seerr requests and Sonarr series tags.
This stack installs the UI only. It creates no rules, deletes no files and leaves Tdarr unchanged.

## Setup

- Requires Traefik with DuckDNS TLS and external network `proxynet`. No host port or media mount is needed.
- Set DOCKER_BASE_PATH, PUID, PGID, TZ (America/Chicago) and TRAEFIK_BASE_DOMAIN in Arcane.
  Pre-create `${DOCKER_BASE_PATH}/maintainerr` writable by PUID and PGID. It persists configuration,
  credentials and the database at `/opt/data`. Protect its backups.
- Generate a dedicated Traefik Basic Auth entry with `htpasswd -nB admin`. Store the entire output
  as MAINTAINERR_AUTH in Arcane. In a local env file single-quote the value to preserve dollar signs.
- After approval, sync `docker/maintainerr` from main in Arcane. Verify anonymous access returns HTTP 401.
  Development URL is https://maintainerr.dev-picaro-house.duckdns.org.
  Other environments use `https://maintainerr.${TRAEFIK_BASE_DOMAIN}`.

## Initial review

Connect Jellyfin, Seerr and Sonarr in Settings over proxynet. Test each connection before creating rules.
API credentials can grant deletion rights even without media mounts. Leave movie cleanup disabled.
Start with a whole-show collection named `permanent` for series favorited by any Jellyfin user.
Use Keep in Maintainerr only and no deletion action. Verify both users separately before enabling
Tag this content. This optionally mirrors membership to a Sonarr tag and does not trigger Tdarr.

Preview requested seasons separately. Exclude parent favorites and incomplete viewing by either
household viewer. Keep cleanup disabled until matches and exclusions have been checked.
