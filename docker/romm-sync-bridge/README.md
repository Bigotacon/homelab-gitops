# ROMM Sync Bridge

Uses [RomM-Syncthing-Sync](https://github.com/amn-96/romm_syncthing_sync) version 3.0.0. Requires a compatible RomM 5.x API and Syncthing with existing saves/states shares. Confirm actual service URLs and host paths before starting. The included platform mapping is from upstream v2.5.1 (MIT).

## Synchronization

Two-way synchronization is enabled by default with writable save and state mounts and `PUSH_ONLY=false`.

- Watch mode is enabled.
- Full initial synchronization is enabled.
- Forced push synchronization is disabled.
- RomM is checked for changes every 30 minutes with the current configuration.

### Syncthing file versioning

Configure both Syncthing folders:

| Folder | Folder type | Versioning | Maximum age |
| --- | --- | --- | --- |
| Game Saves | Send & Receive | Staggered | 365 days |
| Game States | Send & Receive | Staggered | 365 days |

File versioning is configured in Syncthing and persists in its application configuration. It must be configured separately on new deployments.

Syncthing versioning protects against incoming remote changes but does not protect against every local file modification.

Bridge history and backups persist under `DOCKER_BASE_PATH/romm-sync-bridge`.

### Verification status

- Docker Compose validation passed.
- Writable save and state mounts verified.
- Two-way synchronization configuration verified.
- File observer startup verified.
- Syncthing file versioning verified.
- End-to-end save transfers and version restoration remain untested.

UI authentication has not been verified. Traefik routing is enabled and the UI is also available on localhost:8082. Restrict access to trusted networks. Do not expose it publicly. No router forwarding. Monitor locally; an in-image health probe is not verified.

Create proxynet if missing and verify existing save folders before deployment. Configure Arcane after review. Actual save transfer has not been verified.

## Configuration

1. Copy the environment file (only if .env does not already exist):
   ```bash
   cp .env.example .env
   ```

2. Edit the `.env` file with your specific values. Keep real credentials out of Git.

3. Deploy the service:
   ```bash
   docker compose --env-file ../../.env --env-file .env up -d
   ```


### Shared media storage

Set `MEDIA_PATH` for the host environment. Media bind mounts are derived from this directory. Keep application configuration storage separate.
