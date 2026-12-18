# ROMM Sync Bridge

Uses [RomM-Syncthing-Sync](https://github.com/amn-96/romm_syncthing_sync) version 3.0.0. Requires a compatible RomM 5.x API and Syncthing with existing saves/states shares. Confirm actual service URLs and host paths before starting. The included platform mapping is from upstream v2.5.1 (MIT).

Start in push-only mode with read-only save mounts to protect local files. Back up both libraries and enable Syncthing file versioning before testing. Two-way sync requires explicit review, writable mounts and PUSH_ONLY=false. Even push-only mode can change RomM saves. Use test saves first. History and backups persist under DOCKER_BASE_PATH/romm-sync-bridge.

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
