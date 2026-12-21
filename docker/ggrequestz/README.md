# GG Requestz

Game discovery, native accounts and game requests using IGDB. PostgreSQL and
Redis are dedicated to GG Requestz. Access it at
[development](https://ggrequestz.dev-picaro-house.duckdns.org) or
[production](https://ggrequestz.picaro-house.duckdns.org) using
`https://ggrequestz.${TRAEFIK_BASE_DOMAIN}` for the current environment.

## Setup

1. Start Traefik and ensure the external `proxynet` exists. Use private LAN
   DNS or existing Tailscale access. Keep router ingress closed and restrict
   access to the operator until the first native administrator is set up.
2. From this directory, run `cp -n .env.example .env` if the file does not
   exist. Remove the three shared settings from your service .env if using
   the root .env. Otherwise set them to match your environment. Use Linux
   paths in Ubuntu and WSL.
3. Replace `GG_SESSION` and `GG_DB_PASSWORD` with independent random values
   (run `openssl rand -hex 32` twice). Keep them stable and private.
   Fill in the IGDB client ID and secret using the same credentials as RomM.
   Remove the IGDB placeholders if inheriting real values from the root .env.
   Configure the optional integrations below before starting or later by
   updating the private environment and recreating GG Requestz.
4. In Arcane, supply the same variables and set up Git Sync from main after
   merge approval. For a manual local test only, use the commands below.
   Never start a second copy of an Arcane-managed project.

```bash
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d --wait
docker compose --env-file ../../.env --env-file .env ps
```

   Open the relevant HTTPS URL and complete native administrator setup.
   Review registration and roles before inviting users.

## Integrations

| Variable | Value or purpose |
| --- | --- |
| `ROMM_SERVER_URL` | `http://romm:8080` on proxynet. Explicitly empty disables the library integration. |
| `ROMM_API_TOKEN` | Create a RomM Client API Token with the `roms.read` scope in its UI and enter privately. |
| `LIBRARY_SYNC_ENABLED` | Set to `true` after configuring RomM to enable periodic indexing, approximately every 15 minutes. |
| `REQUEST_WEBHOOK_URL` | Copy the approved-request webhook from ROMarr System → GG Requestz requests. Use the internal host `romarr:6868`. |

The RomM public link is derived from the Traefik base domain. GG Requestz
reads library availability directly from RomM. For ROMarr, the full private
webhook URL follows this format:

```dotenv
REQUEST_WEBHOOK_URL=http://romarr:6868/api/v1/webhook/ggrequestz?apikey=replace-with-romarr-api-key
```

The query key is a credential. Use the URL built by ROMarr, including correct
URL encoding, and keep the full value out of Git, shared logs and reports.
Leave the variable empty until only authorized sources can participate in
acquisition. The webhook is configured through the environment. Automatic
approval is a native setting or role permission. Keep global automatic
approval off until tested; administrators can already approve automatically.

GG Requestz sends approved requests to ROMarr, which uses the first platform
label or alias for mapping (for example Game Boy Advance maps to gba). A 202
response means accepted for processing. Inspect ROMarr History for the result.

The existing ROMarr, RomM, ROM Hub and VPN projects stay unchanged. ROMarr
continues using its configured authorized sources and download client. Confirm
the current category and path mappings in ROMarr before enabling requests.
GG Requestz needs no direct media mounts or VPN namespace.

## Storage and health

- PostgreSQL persists requests, accounts and application settings under
  `${DOCKER_BASE_PATH}/ggrequestz/postgres`. Use a Linux-backed data directory
  with writable database permissions. Redis is a disposable cache.
- Only GG Requestz joins proxynet. PostgreSQL and Redis are on an internal
  network with no published ports. GG Requestz uses HTTPS via Traefik on
  internal port 3000.
- PostgreSQL and Redis must be healthy before startup. The application uses
  the upstream healthcheck. A single PM2 worker and bounded cache limit
  resource use.

## Verification and troubleshooting

Confirm a healthy stack and the HTTPS `/api/health` endpoint. If startup fails,
check database storage permissions and secrets. If HTTPS is unavailable,
check DNS, Traefik and proxynet. Inspect logs privately and redact credentials.

Check a known owned game against the RomM library. With only authorized
sources enabled, submit one freely licensed or authorized test game using
one platform. Verify approval, the ROMarr queue and the completed import in
RomM. Scan the library if necessary. Check GG Requestz again after syncing.
Verify account and request persistence after a restart. These live checks
require a running installation.

Open duplicates are usually rejected by title/type or IGDB ID/type. Different
IDs, platform variations, stale metadata and reopened requests can bypass
the guard. Check availability before approval. ROMarr completion callbacks
to GG Requestz were not identified for these pinned releases. Mark requests
fulfilled manually where needed.

## Backup and rollback

Keep an encrypted backup of the private environment and database (for
example, a PostgreSQL dump taken while the application is stopped). Verify
the backup before updates. Disable only this project in Arcane or use
`docker compose --env-file ../../.env --env-file .env down` for an unmanaged
local deployment. Retain database storage. Revert through a reviewed PR if
needed and use a compatible backup for database migrations. Existing ROMarr
downloads are unaffected by stopping GG Requestz.

## References

- [GG Requestz v1.5.1](https://github.com/XTREEMMAK/ggrequestz/tree/v1.5.1)
- [ROMarr GG Requestz setup](https://github.com/BlizzHacker/romarr/blob/v1.30.1/docs/INSTALL.md)
