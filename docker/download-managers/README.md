# Download managers

Gluetun, qBittorrent and slskd share one Compose project so both clients use only the VPN network namespace. Gluetun's built-in health check gates startup. No peer ports are published to the host; VPN input ports are disabled by default. No router forwarding is needed. AirVPN forwarding is optional and requires explicit user configuration; if enabled, use distinct assigned ports matching the client ports and VPN_INPUT_PORTS. Do not enable UPnP/NAT-PMP in qBittorrent.

Access https://qbittorrent.<base-domain> and https://slskd.<base-domain> or localhost:8081 and localhost:5030. Radarr/Sonarr/Lidarr use gluetun:8081 on proxynet. Change qBittorrent's temporary admin password immediately. Configure save paths under /data/downloads. slskd sharing is not enabled by this template; only share authorized files intentionally. Create music and incomplete/slskd directories with appropriate permissions. Back up application data under DOCKER_BASE_PATH.

Copy .env.example to .env if absent; fill real AirVPN and Soulseek credentials locally. Ensure proxynet and /dev/net/tun exist. Run docker compose --env-file .env.example config --quiet then docker compose up -d on development only. Verify VPN egress and kill switch before using clients; recreate the entire project if Gluetun is replaced. Verify client web endpoints externally; in-image client health probes not verified. No deployment or forwarding has been performed.

[slskd VPN documentation](https://github.com/slskd/slskd/blob/master/docs/vpn.md) · [Gluetun](https://github.com/qdm12/gluetun)
