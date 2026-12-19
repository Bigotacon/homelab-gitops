# Aurral

Aurral provides discovery, playback and full-album requests. Its official Lidarr
plugin hands albums to Lidarr over proxynet at http://lidarr:8686. Lidarr owns
indexers, downloads, imports and quality and metadata profiles. Aurral scans
the result read-only. Jellyfin independently serves the same music. Its API
at http://jellyfin:8096 is optional for playback and used for listening history.
No database service, host port, VPN sidecar or additional worker is needed.
The pinned image has no HEALTHCHECK, so Compose uses its Node runtime and
GET /api/health/live. The internal port 3001 can coexist with Uptime Kuma.

## Deploy

Use Docker Compose v2 or newer and Python 3.10+ on Ubuntu or in a Docker
Desktop integrated WSL distribution. Use the same Docker context as Arcane.
Start Traefik, Jellyfin and Lidarr on external proxynet first. Keep the new
route private and bootstrap immediately. Onboarding is public until claimed.

Set the six .env.example variables in Arcane or the shared root .env.
DOCKER_BASE_PATH and MEDIA_PATH are absolute Linux paths on the Docker host.
Use the existing numeric PUID and PGID, TZ=America/Chicago and the environment's
TRAEFIK_BASE_DOMAIN without scheme or wildcard. Do not override shared values
with sample paths in the service .env.

| Host under the specified variable | Container | Purpose |
| --- | --- | --- |
| DOCKER_BASE_PATH/aurral/config | /config | Private SQLite, users, settings, keys, jobs and plugins |
| MEDIA_PATH/downloads/aurral | /data/downloads/aurral | Writable native Library and playlist files, exclude from download cleanup |
| MEDIA_PATH/music | /data/music | Existing Lidarr and Jellyfin music, read-only here |

Create the first two directories as the service user or grant that UID write
access before deployment. Require read and traverse access on existing music.
The image adjusts config ownership. Never assign the entire music tree to it.
Use native Linux storage for the production SQLite directory.

After merge, from the repository root on each host, with a trusted shared .env
containing shell-compatible assignments and the correct user selected, run

```bash
git switch main
git pull --ff-only origin main
(
  . ./.env
  # G3 provisioning prepares these paths. Check the mounted UUID first.
  test -w "${DOCKER_BASE_PATH:?}/aurral/config" &&
    test -w "${MEDIA_PATH:?}/downloads/aurral" &&
    test -d "${MEDIA_PATH:?}/music"
)
docker network inspect proxynet >/dev/null || docker network create proxynet
cd docker/aurral
test -e .env || touch .env
docker compose --env-file ../../.env --env-file .env config --quiet
```

In Arcane Git Sync select main, docker/aurral/docker-compose.yml, supply the
shared variables and sync once. For a standalone manual deployment only, run
the following from docker/aurral instead of starting a second managed copy.

```bash
docker compose --env-file ../../.env --env-file .env up -d --wait --wait-timeout 150
```

## One-time application setup

From docker/aurral run

```bash
python3 bootstrap.py
```

Enter the native admin username and password when prompted. Use the existing
account on reruns. For unattended use, supply AURRAL_USERNAME and
AURRAL_PASSWORD through a private host environment. For a temporary local
launcher run `python3 bootstrap.py --make-local` in a private terminal, then
run the printed sh command. It creates a mode 0600 plaintext file in /tmp
and removes it before launching. Delete it yourself if unused. Never sync it.
Run only one bootstrap at a time across all checkouts.

The script checks repository container names when present, reads simple
KEY=value lines from the root and service .env files without executing them,
and inspects the running containers, mounts, network and Traefik rule.
Process variables override file values. It uses Node inside Aurral for
internal requests, passing credentials on stdin. No keys go in URLs or logs.
Docker access is privileged. Protect the checkout, host and plugin catalog.

- First run creates a native admin with network bypass off and disables
  yt-dlp fallback. Reruns sign in without resetting passwords or changing
  download settings. Sessions are closed after use. There is no separate
  approval switch for this admin's direct requests. No request is submitted.
- Adds /data/music as read-only if absent. Reads Lidarr /config/config.xml,
  with a host fallback under DOCKER_BASE_PATH/lidarr/library or LIDARR_API_KEY.
  Validates /data/music and both default profiles. Installs the official
  catalog plugin if missing, sets new installs to priority 1, tests and enables
  them. Plugins are upstream-managed separately from the Renovate image pin.
  Existing disabled plugins stay disabled, including after interrupted setup.
  Review Settings > Plugins > Lidarr, test and enable it if needed. For partial
  or custom settings check the URL, key and root there. Under Downloads >
  Download clients check source order and disable unwanted fallbacks.
  Single tracks and flows cannot use this album-only plugin. Leave root
  monitoring inheritance off to limit new acquisitions to requested albums.
- Native MusicBrainz and Deezer discovery need no personal key. Existing
  providers are retained. Optional TICKETMASTER_API_KEY can supply concert
  data. Link personal ListenBrainz or other accounts in Settings only if
  desired. No external registrations or scrobbling consent are assumed.
- Uses the same login for Jellyfin unless JELLYFIN_USERNAME and
  JELLYFIN_PASSWORD are supplied separately. Checks Dashboard > Libraries
  for a Music library containing /data/music. Add that folder there and
  enable real-time monitoring if missing. To also serve native Aurral music
  and M3U playlists, a separate reviewed Jellyfin bind mount is needed
  for MEDIA_PATH/downloads/aurral at /data/downloads/aurral before adding
  it to the library. This project leaves Jellyfin unchanged.
- Optional history requires Dashboard > Plugins > Catalog > Playback Reporting.
  Install, restart Jellyfin when convenient and rerun bootstrap. Only then
  does it reuse or create a dedicated Aurral key through /Auth/Keys and link
  Settings > Listening > Jellyfin. Existing history links are retained.
  If key listing requires elevation or multiple keys match, provide the
  authorized JELLYFIN_AURRAL_API_KEY privately. For manual linking enter the
  internal URL above, Jellyfin username and dedicated key, then Connect Jellyfin.
  History begins when Playback Reporting starts recording.

FAIL exits nonzero. Correct the named prerequisite and rerun. SKIP calls out
optional checks or actions requiring review. For 401/403 verify native
credentials and admin privileges. For plugin errors verify GitHub egress,
safe mode and the Lidarr key. For unhealthy startup check ownership and
`docker inspect -f '{{.State.Health.Status}}' aurral`. If a first run stops
after account creation review yt-dlp under Downloads before making requests.
Do not share raw diagnostics. No direct database edits are needed.

## Pocket and access

Use [Aurral Pocket for iOS](https://github.com/dylfrancis/aurral-pocket)
and add a custom server using the HTTPS origin without /api. Sign in using
the native account. Check Settings > About for the client target and server
version. Pocket targets a specific release (3.4.0 at review, server 3.4.1).
Check compatibility before upgrades. The bootstrap checks GET
/api/health/bootstrap for the app contract, not every Pocket feature.

- Development uses https://aurral.dev-picaro-house.duckdns.org.
- Production uses https://aurral.${TRAEFIK_BASE_DOMAIN}. Resolve the hostname
  to Traefik's LAN address at home. No VPN is needed on that network.
- Away, enable Pocket's built-in Tailscale connection, authorize its own
  node on the tailnet and allow it to reach Traefik on TCP 443. This is
  app-only and does not require the iPhone-wide Tailscale VPN. Arrange
  split DNS to a reachable tailnet address or route the LAN subnet and
  DNS server. Test on cellular. A system Tailscale connection is another
  option. DuckDNS DNS-01 handles certificates, not private routing.
  If HTTPS fails check DNS, tailnet access, wildcard certificate and
  Traefik websecure. Do not open a public port to fix private DNS.

## Recovery and references

Stop Aurral for a consistent encrypted Zerobyte backup of both writable
directories. Back up Lidarr, Jellyfin and music independently. Restore to
the same paths and ownership with the matching image before upgrades.
Check migrations before reverting. On a fresh G3 deployment use its own
environment and bootstrap again. If restoring dev settings, verify the
stored plugin keys against production first. The script preserves them.

[Docker](https://docs.aurral.org/getting-started/docker/) ·
[Lidarr](https://docs.aurral.org/integrations/lidarr/) ·
[Jellyfin](https://docs.aurral.org/integrations/jellyfin/) ·
[Server routes at v3.4.1](https://github.com/lklynet/aurral/tree/v3.4.1/backend/routes) ·
[Plugin source](https://github.com/lklynet/aurral-plugins/tree/main/lidarr).
The onboarding, plugin and history handlers are version-sensitive.
Recheck those contracts when reviewing Renovate updates.
