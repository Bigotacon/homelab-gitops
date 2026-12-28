# Homarr

Private, mobile-friendly launchpad for Picaro House, using Homarr's native
boards, integrations, and widgets. Deploy one project on the G3 (production);
local development uses the same Compose file and separate appdata and secrets.

- Production: https://homarr.picaro-house.duckdns.org
- Development: https://homarr.dev-picaro-house.duckdns.org
- Portable URL: `https://homarr.${TRAEFIK_BASE_DOMAIN}`

## Deployment

The image is pinned to [v2.17.1](https://github.com/homarr-labs/homarr/releases/tag/v2.17.1)
and its [multi-platform registry digest](https://github.com/homarr-labs/homarr/pkgs/container/homarr).
It provides SQLite, internal Redis, a healthcheck against `/api/health/live`
and port 7575; no separate database, Redis service, published host port,
Docker socket, privileged mode or additional network is needed. Traefik on
`proxynet` is required. The Docker and Kubernetes management features are disabled.
Application data is owned by the selected PUID/PGID through the upstream entrypoint.

After PR approval and merge, configure a new Arcane Git Sync project named
`homarr`, targeting G3, branch `main`, Compose path
`docker/homarr/docker-compose.yml`. Do not deploy a duplicate project if
Homarr is already present. Local testing uses a feature branch, an
independent data directory and its own environment.

Set the following in the Arcane project environment (or local ignored
`.env` files, following the root README):

| Variable | Purpose |
| --- | --- |
| DOCKER_BASE_PATH | Existing host data root, e.g. /docker on G3 |
| PUID / PGID | Existing host application UID/GID |
| TZ | America/Chicago |
| TRAEFIK_BASE_DOMAIN | Host-specific DuckDNS domain |
| HOMARR_SECRET_ENCRYPTION_KEY | Private unique 64-character hexadecimal key; passed as SECRET_ENCRYPTION_KEY |

Generate the key locally with `openssl rand -hex 32`. Set it in Arcane's
private environment/secret settings; if using the existing encrypted
environment workflow, add the same variable to the environment's encrypted
secret material outside Git. Keep a recoverable copy in your secret store.
Never reuse the dev key on production, commit the real key or rotate it without
following Homarr's documented backup/restore process. The sample value is
deliberately not a real key. Do not put integration credentials in Compose;
enter them in Homarr after onboarding.

The bind mount is `${DOCKER_BASE_PATH}/homarr/appdata` (create it if necessary
with permissions restricted to the application user; preserve existing data).
Local validation from this directory:

```sh
docker compose --env-file .env.example -f docker-compose.yml config --quiet
```

For a manual dev run only, set actual variables and secrets in the ignored
environment files, then use the root README's two-env-file command. Do not
start a second instance of an Arcane-managed project.

## First-run board

1. Open the environment's HTTPS URL from a trusted client. Complete onboarding
   and create an administrator with local credentials. Set the usual server
   address to the friendly HTTPS URL. Keep the board private, verify a signed-out
   browser cannot see it, and do not give anonymous users access to integrations.
2. Name the board **Picaro House** and make it the default landing board.
   Skip Workshop/Assistant/MCP setup and Docker discovery. Create app tiles
   in Management > Apps, with browser-facing HTTPS URLs (the hostnames below
   use the environment's domain; use the actual configured Ops domain for Pi
   services). Use a consistent icon style and concise names.
3. Create the supported integrations in Management > Integrations. Use the
   container URLs below for services on the same `proxynet` and the friendly
   URL for services on Ops; test each connection, then link it to its app.
   Keep credentials private and use least privilege supported by each service.
   Use read-only viewing where possible; request and download controls can
   change upstream state.
4. Edit the board: place a short row of Jellyfin, Seerr, BookOrbit, RomM and
   Aurral shortcuts above the Media Requests and Download Client widgets.
   Enable Spotlight app search and the Seerr media search integration.
   Add a compact upcoming release Calendar (Radarr/Sonarr; Lidarr optional)
   and recently added Jellyfin media below. Keep the download table focused
   on name, progress, download speed and ETA; advanced view can show more.
5. Group the remaining tiles by Media, Retro gaming, Books/documents and
   Infrastructure. Place Uptime Kuma (issues first), Beszel System Stats,
   Prowlarr status and DNS statistics in the infrastructure section or on
   a separate private Ops board. Add RomM and Paperless statistics if useful.
   Tdarr comes after it is deployed.
6. In board edit mode configure the phone/small viewport separately:
   a single-column flow for request, downloads, and calendar widgets, with
   compact two-column shortcut tiles where they fit. On desktop place
   requests and downloads side by side. Check the iPhone viewport in portrait,
   tap targets, widget scrolling, navigation, and authentication after sign-in.

## Integration and shortcut inventory

All apps below get a browser shortcut (`https://<host>.<environment-domain>`).
The native integration registry was checked against the pinned release.
Internal URLs are based on current main Compose definitions; live reachability
and authorization must still be tested. No credentials or IDs are assumed.

| App | Browser host | Native integration (server URL) | Widget / credentials |
| --- | --- | --- | --- |
| Jellyfin | jellyfin | http://jellyfin:8096 | Media streams, recent releases; API key or user/password |
| Seerr | seerr | http://seerr:5055 | Request list/stats, Spotlight media search; API key |
| Radarr | radarr | http://radarr:7878 | Calendar (movies); API key |
| Sonarr | sonarr | http://sonarr:8989 | Calendar (episodes); API key |
| Lidarr | lidarr | http://lidarr:8686 | Calendar (music); API key |
| Aurral | aurral | Shortcut only | No native integration |
| qBittorrent | qbittorrent | http://gluetun:8081 | Downloads, progress, speeds; existing Web UI username/password |
| slskd | slskd | http://gluetun:5030 | Download list (list-only); API key |
| Tdarr | tdarr when deployed | Native, endpoint TBD | Transcoding queue/worker stats; API key if enabled; stack not on main at review |
| RomM | romm | http://romm:8080 | Statistics (platforms, games, saves, states, file size); no separate key, stats endpoint must be reachable |
| Romarr | romarr | Shortcut only | No native integration |
| GG Requestz | ggrequestz | Shortcut only | No native integration |
| BookOrbit | bookorbit | Shortcut only | No native integration |
| Paperless-ngx | paperless | http://paperless-ngx:8000 | Document/inbox statistics; API token |
| Arcane | arcane | Shortcut only | No Docker socket or native Arcane integration |
| Beszel | beszel | http://beszel:8090 | System Stats (CPU, memory, disk, network), notifications; username/password |
| Uptime Kuma (Ops) | uptime-kuma on Ops | Actual Ops HTTPS base URL | Monitor status, uptime and response; status page slug |
| AdGuard Home (G3) | adguard | http://adguard-home:80 | DNS statistics/controls; username/password |
| AdGuard Home (Ops) | adguard on Ops | Actual Ops HTTPS base URL | Separate DNS statistics/controls; username/password |
| Syncthing | syncthing | Shortcut only | Syncthing Relay integration is not a Syncthing file-sync integration |
| Zerobyte | zerobyte | Shortcut only | No native integration |
| Prowlarr | prowlarr | http://prowlarr:9696 | Indexer status/test; API key |

The Ops endpoints run on a different Docker host, so container aliases from
G3 cannot be used there. Confirm the Pi's actual routed hostnames and reachability
from Homarr. Optionally add the Ops Syncthing tile with its actual URL.
For Uptime Kuma, use the instance root URL and separately enter the status-page
slug; only monitors included in that page appear in Homarr. Do not expose internal
monitor details to untrusted networks or disable authentication to make it work.

qBittorrent and slskd remain behind Gluetun and use its allowlisted web/API
ports. Do not use a separate network namespace, alter firewall settings,
publish their ports, or disable authentication. For qBittorrent 5.1.2,
the native download widget supports username/password; generic API-key
requests require 5.2+ and are not needed. If a local API request is blocked
by host validation, check the existing allowed hosts and HTTPS route rather
than relaxing security controls.

### Request-to-download workflow

Seerr Spotlight search/request + Media Request List show the request stage;
Download Client combines qBittorrent and slskd transfers with progress and
speed; the Radarr/Sonarr Calendar shows expected media and Jellyfin's Media
Releases shows library arrivals. These can sit together on one board without
middleware. They do **not** automatically correlate one Seerr request ID to
a torrent/track, import, failure, and available file as a single lifecycle row.
Use the native app shortcuts for queue errors and detailed troubleshooting.
A custom cross-service workflow widget is intentionally deferred.

## Backups and verification

- Zerobyte already mounts the host Docker data root read-only at `/docker`;
  the Homarr bind is therefore visible as `/docker/homarr/appdata`.
  Add it to the existing encrypted OneDrive backup job or verify the job
  already covers it. Keep the encryption key independently recoverable.
- For a consistent SQLite snapshot, use Management > Tools > Backup to export
  the native backup ZIP into a protected location included in Zerobyte, or
  stop only Homarr during a cold appdata backup. A live file copy alone is
  not a verified database backup. The ZIP is sensitive and must not enter Git.
  Restore to an isolated instance and verify board, credentials and widgets.
- Before deploying, inspect G3 for an existing Homarr container/route and
  check `proxynet` and the host data path. No new host port is published;
  existing Traefik ports remain unchanged.
- After Arcane deploys, run `docker ps --filter name=homarr` and
  `docker inspect homarr --format '{{.State.Health.Status}}'`; wait for healthy.
  Check HTTPS and certificate without bypassing TLS from a LAN client and
  again outside Wi-Fi via authorized Tailscale/subnet routing. Confirm DNS
  points to the G3 on both paths; do not open router ports.
- Verify each integration in the UI, including a legitimate test download
  and media request, observed transfer progress, calendar and system
  telemetry. Do not run requests/downloads solely to fabricate a successful
  test. Add a test tile, recreate the container via Arcane, then confirm
  the tile and integrations persist and the application remains healthy.
- Optional: add a private HTTPS monitor in Ops Uptime Kuma using the friendly
  URL and existing alert policy.
- Rollback: disable the Homarr project in Arcane and revert the PR in Git
  through normal review; retain appdata and secrets. For version downgrades
  check schema compatibility and restore a pre-upgrade backup.

## Sources

- [Release and image](https://github.com/homarr-labs/homarr/releases/tag/v2.17.1)
- [Pinned integration registry](https://github.com/homarr-labs/homarr/blob/v2.17.1/packages/definitions/src/integration.ts)
- [Pinned image healthcheck](https://github.com/homarr-labs/homarr/blob/v2.17.1/Dockerfile)
- [Reference homelab Compose](https://github.com/locus313/homelab-gitops/tree/main/docker/homarr)
- [Docker install](https://homarr.dev/docs/getting-started/installation/docker/)
- [Environment variables](https://homarr.dev/docs/advanced/environment-variables/)
- [Integration configuration](https://homarr.dev/docs/management/integrations/)
- [Widget guides](https://homarr.dev/docs/widgets/)
- [Download widget](https://homarr.dev/docs/widgets/downloads/)
- [Backup/restore](https://homarr.dev/docs/management/backup/)
