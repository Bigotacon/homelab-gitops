# Maintainerr

Review media retention using Jellyfin favorites and watch history, Seerr requests and Sonarr series tags.
This stack installs the UI only. It creates no rules, deletes no files and leaves Tdarr unchanged.

## Setup

- Requires Traefik with DuckDNS TLS and external network `proxynet`. No host port or media mount is needed.
- Set DOCKER_BASE_PATH, PUID, PGID, TZ (America/Chicago) and TRAEFIK_BASE_DOMAIN in Arcane.
  Compose automatically creates `${DOCKER_BASE_PATH}/maintainerr` if missing. It persists configuration,
  credentials and the database at `/opt/data`. Protect its backups.
  Maintainerr runs as PUID:PGID and requires write access; if Docker creates a root-owned directory,
  correct its ownership on the host before retrying (on G3 with PUID=PGID=1000:\n  `sudo chown 1000:1000 /docker/maintainerr`).
- Before deployment, confirm access is restricted to trusted administrators using an approved access-control method. HTTPS alone does not authenticate users. Do not expose this dashboard publicly or connect deletion-capable APIs until access is secured.
- After approval and access-control verification, sync `docker/maintainerr` from main in Arcane.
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
