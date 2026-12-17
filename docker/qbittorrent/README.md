# qBittorrent

Independent project; requires a running, healthy container named gluetun. Uses container:gluetun exclusively; do not add networks or ports. Access https://qbittorrent.<base-domain> or localhost:8081 through Gluetun. Radarr/Sonarr/Lidarr use gluetun:8081. Change temporary admin password, disable UPnP/NAT-PMP, and use /data/downloads. QBITTORRENT_PORT is a listening port, not a forwarding rule. Recreate this client after Gluetun is recreated. Config persists under DOCKER_BASE_PATH/qbittorrent/config. Verify VPN egress and UI; in-image health probe not verified.

Copy .env.example to .env if absent, fill real values locally, and run `docker compose --env-file .env.example config --quiet` before local `docker compose up -d`. Never commit secrets. Configure Arcane as a separate project after review.
