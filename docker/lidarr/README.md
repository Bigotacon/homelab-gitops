# Lidarr

Music library management. Access https://lidarr.<base-domain> or localhost:8686. Set root folder /data/music and download client paths under /data/downloads. Configure authentication and indexers in the UI. Config persists in DOCKER_BASE_PATH/lidarr/library. Monitor the UI with Uptime Kuma; an in-image health probe has not been verified. [Image documentation](https://docs.linuxserver.io/images/docker-lidarr/).

Create proxynet if missing and prepare required host directories before deployment. Configure Arcane after PR approval. Verify authentication and functionality locally before production. Back up persistent data before upgrades.

## Configuration

1. Copy the environment file (only if .env does not already exist):
   ```bash
   cp .env.example .env
   ```

2. Edit the `.env` file with your specific values. Keep real credentials out of Git.

3. Deploy the service:
   ```bash
   docker compose up -d
   ```

## Shared API authentication

Set `MUSIC_LIDARR_API_KEY` in Arcane Global Variables for the G3 environment before deploying. Use the existing key if preserving client access, or generate a new independent key with `openssl rand -hex 16` to rotate it. Lidarr's native `LIDARR__AUTH__APIKEY` overrides config.xml ([documentation](https://wiki.servarr.com/lidarr/environment-variables)). Soularr consumes the same key through environment substitution. Rotating the key invalidates existing integrations; update Aurral's Lidarr settings and any other clients after recreating Lidarr. Never commit real keys.
