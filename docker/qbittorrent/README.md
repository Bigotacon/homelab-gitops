# qBittorrent

Independent project; requires a running, healthy container named gluetun. Uses container:gluetun exclusively; do not add networks or ports. Access https://qbittorrent.<base-domain> or localhost:8081 through Gluetun. Radarr/Sonarr/Lidarr use gluetun:8081. Change temporary admin password, disable UPnP/NAT-PMP, and use /data/downloads. QBITTORRENT_PORT is a listening port, not a forwarding rule. Recreate this client after Gluetun is recreated. Config persists under DOCKER_BASE_PATH/qbittorrent/config. Verify VPN egress and UI; in-image health probe not verified.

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

Configure Arcane as a separate project after review.
