# GG Requestz

Discover games through IGDB and request one platform at a time. Use
[development](https://ggrequestz.dev-picaro-house.duckdns.org) or
[production](https://ggrequestz.picaro-house.duckdns.org) once deployed.
The portable address is `https://ggrequestz.${TRAEFIK_BASE_DOMAIN}`.
Use private LAN DNS or the existing Tailscale DNS and route. Keep router
ingress closed. No host ports, SSO or new tunnels are required.

## How a request travels

Traefik forwards HTTPS to GG Requestz on proxynet port 3000. Native basic
accounts, requests and settings live in PostgreSQL under
`${DOCKER_BASE_PATH}/ggrequestz/postgres` on local disk. Redis is disposable.
Both dependencies use only the private backend network. One PM2 worker and
a 128 MB cache eviction threshold limit overhead.

GG reads RomM at http://romm:8080 with a read-only client token and links
browsers to the routed RomM site. The native library index refreshes about
every 15 minutes. Check availability before approval. Missing metadata,
stale scans and title mismatches can hide existing copies. The open-request
guard matches request type plus IGDB ID, or normalized title when the ID is
absent. Mixed IDs, reopened requests and manual retries can still duplicate
acquisitions. The guard does not distinguish platforms.

Approval sends a server-side POST to ROMarr on port 6868 at
`/api/v1/webhook/ggrequestz`. ROMarr resolves the **first** platform name
or alias to its own slug (Game Boy Advance → gba). Numeric IGDB platform
IDs are not the mapping contract. Check a label with `--platform` before use.
There is no receiver registration step. ROMarr's GGREQUESTZ_URL is an
optional reverse link. HTTP 202 means accepted for asynchronous processing.
Check History for the result. No supported ROMarr completion callback was
identified for these pins. Verify the import in RomM and mark fulfilled
manually if needed. Reapproval can dispatch again.

## One-time setup

1. Start the existing Traefik, RomM, docker/rommarr and docker/vpn projects.
   Confirm the media filesystem is mounted. Verify **only authorized sources**
   can participate in automatic searches before accepting requests. The webhook
   cannot select a source. Leave acquisition disabled if this cannot be assured.
   Keep existing Hub plugins including Vimm.net. Catalogue access alone does
   not grant import capability. GG has no media mounts or download client.
2. Check ROMarr's existing torrent client uses gluetun:8081, category
   `roms`, and translates `/data/downloads/roms` to `/downloads/roms`.
   Both download roots bind `${MEDIA_PATH}/downloads`. ROMarr's `/roms`
   and RomM's `/romm/library/roms` must share `${MEDIA_PATH}/roms`.
   The script compares running mounts, network namespace and WebUI port.
   Client category, path mapping rules and source permissions require UI review.
3. In RomM create a Client API Token with `roms.read`. Save it privately.
   Existing token plaintext cannot be assumed recoverable. From Ubuntu or
   WSL with Python 3, curl and Docker Compose v2, run the following from the
   repo root after setting shared values in the root .env. Use a private
   checkout with restricted NTFS ACLs on Windows or the WSL Linux filesystem.
   **Skip copying the service example**. It is for CI.

```bash
cd docker/ggrequestz
python3 configure.py --platform "Game Boy Advance"
```

The script reads RomM's IGDB pair and ROMarr's environment or persisted API
key. It prompts privately for the token (or accepts GG_ROMM_TOKEN from a
secret manager), generates database and session secrets and exclusively
creates an ignored .env with mode 0600. Repeat runs preserve existing files.
If credentials change, securely edit the affected GG variables and recreate
the app through its manager. GG_ROMARR_KEY is URL encoded. Never regenerate
database credentials over existing data. Recover missing values from backup.
Keep inspect output, rendered config, request URLs and access logs private.
The native webhook includes a query credential over trusted Docker networking.

4. After approval and merge, configure Arcane Git Sync for
   `docker/ggrequestz/docker-compose.yml` on main with the six private
   GG variables and shared DOCKER_BASE_PATH, TZ and TRAEFIK_BASE_DOMAIN.
   Arcane may use a separate checkout. Transfer values via its private
   environment settings. For an unmanaged local installation only, run
   `docker compose --env-file ../../.env --env-file .env up -d --wait`.
   Keep first access restricted to the operator until native admin setup
   is complete. Review registration and role permissions before inviting users.
5. Run `python3 configure.py --verify` on the Docker host. It reads the
   live environment, checks storage and health, queries RomM and ROMarr
   from GG, checks the receiver schema and tests routed TLS. No requests
   are sent. Admins and roles with request.auto_approve can dispatch
   immediately even with global auto-approval off. Only after verifying
   sources, optionally run `python3 configure.py --auto-approve` to enable
   it for **everyone**. Supply just the logged-in native admin's
   basic_auth_session cookie value at the hidden prompt. The script uses
   the pinned admin UI endpoint over container loopback and checks the
   stored setting. Sign out afterward. If the session expires or the UI
   contract changes, use Admin Settings. Disable globally there as well.

## Acceptance and troubleshooting

- Run `python3 -B -m unittest` and
  `docker compose --env-file .env.example config --quiet` for offline checks.
- DNS or TLS failures require checking split DNS, proxynet, Traefik and
  DuckDNS certificate issuance. Check database directory permissions and
  migration health for startup failures. Use Linux-native storage for
  PostgreSQL if Windows bind permissions fail.
- With a regular unprivileged account, check a known library title, then
  request **one** freely licensed game absent from RomM with a verified
  authorized source. Confirm pending produces no queue item and duplicate
  submission identifies the open request. Approve once. Inspect ROMarr
  History and the queue before retrying. For 401/403 check key rotation
  and token scope. For 422 check the first platform label. If accepted but
  idle, inspect enabled sources, download permissions and client mappings.
- Verify the file under the mapped library folder. Run a targeted RomM
  scan if needed, confirm the game and platform in RomM, then check GG
  after the next index pass. Restart this project through its manager,
  rerun verification and confirm account, request and settings persist.

## Backup and rollback

Before upgrades stop the GG application and make a private dump outside Git.

```bash
umask 077
docker exec ggrequestz-db pg_dump -U ggrequestz -Fc ggrequestz > "$HOME/gg-$(date +%s).dump"
```

Check the dump with pg_restore --list and validate an isolated restore.
Include it and the protected environment in encrypted Zerobyte backups.
Migrations run on startup. To roll back, stop only this project, disable
its sync and revert the change by reviewed PR. Retain database storage.
For incompatible migrations restore the matching backup into a separate
empty database after approval. Revoke the dedicated RomM token on retirement.
Already accepted downloads remain in ROMarr.

## Upstream contracts

- [GG Requestz release and configuration](https://github.com/XTREEMMAK/ggrequestz/tree/v1.5.1)
- [Approval and duplicate policy](https://github.com/XTREEMMAK/ggrequestz/blob/v1.5.1/src/lib/requestPolicy.server.js)
- [ROMarr webhook setup](https://github.com/BlizzHacker/romarr/blob/v1.30.1/docs/INSTALL.md)
- [RomM library API](https://github.com/rommapp/romm/blob/5.5.2/backend/endpoints/roms/__init__.py)
