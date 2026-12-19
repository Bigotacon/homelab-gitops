# LazyLibrarian

Book and audiobook discovery and management. Access https://lazylibrarian.<base-domain>/home or http://localhost:5299/home. The web UI listens on the verified upstream port 5299; the local port is bound to loopback. LazyLibrarian's configuration persists under DOCKER_BASE_PATH/lazylibrarian/config.

The shared books directory is mounted at `/books`, matching BookOrbit. Downloads share the host directory used by qBittorrent and are mounted at `/data/downloads` in both containers. Set LazyLibrarian's download directory and qBittorrent's save path to `/data/downloads` so both applications see identical paths. Configure qBittorrent in LazyLibrarian with host `gluetun` and port `8081`; qBittorrent shares Gluetun's network namespace, and Gluetun allows inbound access to that Web UI port. Enter any qBittorrent credentials in LazyLibrarian's UI; do not put them in Git.

Prowlarr supports LazyLibrarian as an application. Add it under Prowlarr's Settings > Apps to sync indexers; use `http://lazylibrarian:5299` as the application URL on the shared `proxynet`, then configure the LazyLibrarian API key through Prowlarr's UI.

The image documentation does not specify a health endpoint or image-provided health check, so no healthcheck is configured. The documented `/home` page is the UI path, not a verified health probe. The image tag and digest below were checked against the Docker Hub registry on 2026-12-18; verify both again when updating.

Create `proxynet` if missing and prepare the host directories before deployment. Configure Arcane only after PR approval. Verify access, authentication, download paths, and Prowlarr sync locally before production. Back up persistent data before upgrades.

## Configuration

1. Copy `.env.example` to `.env` only if `.env` does not already exist. Fill in local values; keep real credentials out of Git.
2. From this directory, start the service with both environment files:

   ```bash
   docker compose --env-file ../../.env --env-file .env up -d
   ```

## Verified upstream references

- [LinuxServer.io LazyLibrarian image documentation](https://docs.linuxserver.io/images/docker-lazylibrarian/) documents port 5299, `/config`, `/books`, `/downloads`, `PUID`, `PGID`, and `TZ`.
- [Docker Hub tag metadata](https://hub.docker.com/layers/linuxserver/lazylibrarian/9003fc5f-ls422/images/sha256-0d59180e340586ffbaa8ec29118d618f590316f960e8357c79c0c7c6bc262fa0) confirms the published multi-architecture tag and digest pinned in Compose.
- [Prowlarr supported applications](https://wiki.servarr.com/prowlarr/supported#applications) lists LazyLibrarian.
- [LazyLibrarian documentation](https://lazylibrarian.gitlab.io/) lists qBittorrent among supported torrent clients.
