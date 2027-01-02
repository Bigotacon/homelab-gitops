# Paperless-ngx

Private document archive with native accounts, English OCR, PostgreSQL 18 Alpine and Redis.
Use [development](https://paperless.dev-picaro-house.duckdns.org) or
`https://paperless.${TRAEFIK_BASE_DOMAIN}`. Keep access limited to trusted users,
especially before the first administrator exists.

## Setup

1. Ensure the hostname resolves to Traefik and the external `proxynet` exists.
   Traefik uses its default Docker network, websecure and the DuckDNS wildcard
   certificate. Only Paperless joins proxynet. The existing internal external Docker
   network `backupnet` must also exist for DBackup access to PostgreSQL.
   No host ports are published.
2. Set `DOCKER_BASE_PATH`, `PUID`, `PGID`, `TZ` (America/Chicago) and
   `TRAEFIK_BASE_DOMAIN` in the root .env. Use Linux paths in Ubuntu and WSL.
   Create the four directories below and grant the mapped UID and GID write access.
   Restrict host access to the archive and exports.
3. From this directory, run `cp -n .env.example .env` and remove the five shared
   settings from the local copy so they cannot override the root file.
   Replace `PAPERLESS_DB_PASSWORD` and `PAPERLESS_SECRET_KEY` with separate
   random values (run `openssl rand -hex 64` twice). Store both securely outside
   Git. Keep the key stable. PostgreSQL initializes the password only on first use.
   Set `PAPERLESS_CONSUMER_POLLING_INTERVAL=5` for Windows bind mounts that miss
   file events. The default 0 uses filesystem notifications.
4. For a manual test in WSL or Ubuntu, use the commands below. For Arcane, supply
   the same variables and configure Git Sync after approval. Keep the Compose
   project name stable so it retains its volumes. Avoid running a second stack.

```bash
docker compose --env-file ../../.env --env-file .env up -d --wait
docker compose --env-file ../../.env --env-file .env ps
```

PostgreSQL must accept TCP connections and Redis must answer PONG before Paperless
starts. PostgreSQL also joins `backupnet` for DBackup; Redis remains on the
project’s internal database network only. The Paperless
image checks HTTP on localhost:8000. Open the HTTPS URL, create the first native
superuser and verify sign-out and sign-in.

## Storage and ingestion

Each host directory below is relative to `${DOCKER_BASE_PATH}/paperless-ngx`.
It maps to the same directory name under `/usr/src/paperless` in the app.

| Directory | Contents |
| --- | --- |
| data | Search index, classifier and application state |
| media | Original files in documents/originals, generated archive copies in documents/archive and thumbnails |
| consume | Incoming documents awaiting import |
| export | Native document exports and database backup files |

PostgreSQL uses the project volume `postgres` at `/var/lib/postgresql` (the
PostgreSQL 18 layout). Redis uses `redis` at `/data`. Docker manages both volumes
on Linux filesystems even when the inbox is on a Windows drive.

Upload through the web UI or copy a completed file into consume. Successful
consumption removes the inbox copy. Paperless retains the original separately
from any searchable PDF/A it generates. Use native Storage Paths to organize
managed files. Avoid editing media directly.

Test with two different disposable scans, one per ingestion method. Check task
completion, search for a unique phrase and compare the downloaded original with
its source. The UI can download individual documents. For a portable archive
including metadata, originals and thumbnails, run this with ingestion idle.

```bash
docker compose --env-file ../../.env --env-file .env exec -T paperless document_exporter /usr/src/paperless/export/documents
```

Use `document_importer /usr/src/paperless/export/documents` in an empty instance
of the same Paperless version to test the export. Treat exports as sensitive.

## Backup and recovery

Zerobyte already sees the four directories at `/docker/paperless-ngx` read-only.
Its mount excludes the named PostgreSQL and Redis volumes. File snapshots alone
do not capture the database state.

- Configure DBackup's PostgreSQL source with host `paperless-db`, port 5432,
  database and login `paperless`, and the existing `PAPERLESS_DB_PASSWORD`
  from Arcane. Test the connection and use the existing local destination
  `/backups` with the established retention and failure alert policy.
- Configure an encrypted Zerobyte job for `/docker/paperless-ngx` and verify
  the existing `/backups/databases` job includes the fresh DBackup export.
  Schedule DBackup first; confirm successful exports before the file backup.
- For a known-consistent initial recovery point, pause uploads and inbox
  deliveries, drain pending tasks, and stop only Paperless in an approved
  maintenance window. Leave PostgreSQL and DBackup running, run the database
  backup and then the Zerobyte file/export jobs, verify success, and restart
  Paperless. Independent live schedules are not transactional.
- Test recovery in isolation using the same pinned versions and matching
  secrets: restore the files and corresponding export, restore PostgreSQL via
  DBackup into an empty test database, and start Paperless with an empty Redis
  queue. Verify login, metadata, search and original documents.
  Preserve existing native exports until recovery is proven.


[Setup](https://docs.paperless-ngx.com/setup/) ·
[Configuration](https://docs.paperless-ngx.com/configuration/) ·
[Export and restore](https://docs.paperless-ngx.com/administration/)
