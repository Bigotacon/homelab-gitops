# Soularr

[Soularr 1.2.3](https://github.com/mrusse/soularr/tree/v1.2.3) checks Lidarr's
missing albums, asks slskd to download matches and requests import through
Lidarr. Review the entire monitored list for authorization before starting.
The template processes one album per run and waits 24 hours before retrying a
failed search. It can move or remove files in the completed download folder.
Keep unrelated content and your library outside that folder.

## Connections and storage

There is no Soularr development or production URL. The UI is disabled, no
ports are published and Traefik is disabled for this container. The
[image](https://github.com/mrusse/soularr/blob/v1.2.3/Dockerfile) has no
built-in healthcheck. Check scheduler logs and import history for this worker.

Both environments use the external `proxynet` bridge. Only use these HTTP
API connections on a trusted Docker network. Keys travel in request headers.

| Client setting | Internal API | Meaning of download_dir |
| --- | --- | --- |
| Lidarr | `http://lidarr:8686` | `/data/downloads/music` as seen by Lidarr |
| Slskd | `http://gluetun:5030` | `/downloads` as seen by Soularr |

Both paths refer to `${MEDIA_PATH}/downloads/music`. slskd writes there as
`/data/downloads/music` and keeps incomplete transfers separate. Only Lidarr
needs its library at `/data/music`. Soularr uses `${DOCKER_BASE_PATH}/soularr`
at `/data` for config, paging and failed import state.

slskd shares Gluetun's network namespace. Gluetun already allows TCP 5030
on the Docker interface. Keep peer traffic in the [VPN project](../vpn/README.md).
Soularr uses the two APIs and has ordinary bridge networking.

## Configure before startup

1. Ensure `proxynet` exists. Copy `.env.example` to `.env` only if absent.
   Match `DOCKER_BASE_PATH`, `MEDIA_PATH`, `PUID`, `PGID` and `TZ` across
   all three projects. Service values override the root env file. Set
   `SCRIPT_INTERVAL` to a positive number of seconds between runs (default 300).
   Use Linux paths on Ubuntu or Docker Desktop with WSL integration and
   mounted paths such as `/mnt/c/DockerData` and `/mnt/e/Media`.
2. Create the two host directories above. Grant the shared UID/GID read,
   write and traversal access. Copy `config.ini.example` once to
   `${DOCKER_BASE_PATH}/soularr/config.ini` outside Git. Restrict the file
   to the service account (Linux mode 600 with matching owner, or Windows
   ACLs allowing Docker access). Keep real API key values out of Git.
3. Set `MUSIC_LIDARR_API_KEY` and `MUSIC_SLSKD_API_KEY` once in Arcane Global
   Variables on G3. Use independent raw keys; `openssl rand -hex 16` for
   Lidarr and `openssl rand -hex 32` for slskd. For an existing Lidarr
   installation, preserve its key or explicitly rotate it and update Aurral
   and other clients. Do not define project-level overrides of these globals.
4. Soularr 1.2.3 expands `$LIDARR_API_KEY` and `$SLSKD_API_KEY` natively in
   `config.ini`; Compose maps the global keys to those environment names.
   In an existing configuration, replace only the `api_key` values in the
   corresponding sections with these literal references. Never put the
   slskd role prefix into the shared key. Allow the internal hostname `lidarr`
   if Lidarr filters hosts. For local CLI testing, supply the same keys in
   each project's private environment file, not example placeholders.

5. Start the VPN project as a unit and confirm Gluetun is healthy and slskd
   has loaded the key and connected to Soulseek. Start Lidarr and confirm
   the music root and wanted list. Start Soularr last. Compose cannot enforce
   readiness across projects. After approval configure a separate Arcane
   project with the same variables, or use the following from this directory
   for manual startup only. Avoid a second copy of an Arcane-managed project.

```bash
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

## Verify

From WSL or Ubuntu, use the worker's own user and Python runtime.

```bash
docker exec soularr id
docker exec soularr sh -ec 'test -r /data/config.ini && test -w /data && test -w /downloads'
docker exec soularr python -c 'import socket; socket.create_connection(("lidarr", 8686), 5).close(); socket.create_connection(("gluetun", 5030), 5).close()'
docker logs --tail 80 soularr
```

TCP checks only prove reachability. For a controlled test leave one authorized
missing album monitored. Verify a successful search in slskd, completion under
`downloads/music`, an import in Lidarr history and playable files in
`/data/music`. Check API keys and role on 401/403, and compare bind sources
and host permissions on import errors. Keep logs private.
