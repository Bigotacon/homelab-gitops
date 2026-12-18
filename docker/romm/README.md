# RomM

RomM 5.5.2 manages the ROM library and game metadata with a private MariaDB 11.8.10 database. Traefik routes the UI over `proxynet`; the database uses only `romm-internal`.

## Setup

Create `proxynet` if absent. From this project directory, copy `.env.example` to `.env` only if `.env` does not exist. Set real credentials locally or in Arcane for production; never commit them. Set host paths and the base domain for each environment.

```bash
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

Do not deploy a duplicate of an Arcane-managed project. Configure production credentials before merging deployment changes.

## Metadata providers: The Chef's Choice + HowLongToBeat

- Hasheous: enabled without credentials for hash matching.
- IGDB: obtain client ID and secret from the [Twitch developer console](https://dev.twitch.tv/console/apps).
- SteamGridDB: obtain an [API key](https://www.steamgriddb.com/profile/preferences/api).
- RetroAchievements: obtain an [API key](https://retroachievements.org/settings).
- HowLongToBeat: enabled without credentials for game completion times.

All four credential variables in `.env.example` are required by Compose. ScreenScraper is not configured; other optional providers retain upstream defaults. Existing metadata is not removed by this change. Run appropriate library scans to populate metadata; individual users configure their RetroAchievements usernames in RomM.

See [RomM 5.5 metadata documentation](https://docs.romm.app/5.5.0/getting-started/metadata-providers/).

## Access and persistent data

Development: [RomM](https://romm.dev-picaro-house.duckdns.org) or [Localhost](http://localhost:8080). Portable URL: `https://romm.${TRAEFIK_BASE_DOMAIN}`. The direct UI port is loopback-only; MariaDB is not published.

Persistent data lives under `${DOCKER_BASE_PATH}/romm` (`config`, `resources`, `assets`, `database`). ROMs are mounted from `${MEDIA_PATH}/roms`. Preserve these paths when updating. The Sync Bridge depends on the RomM API.

## Validation

Validate the example configuration with `docker compose --env-file .env.example -f docker-compose.yml config --quiet`. After supplying real credentials, verify container health and provider availability in RomM. Metadata scans and provider authentication require runtime verification.
