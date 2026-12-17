# Gluetun

Independent VPN project for qBittorrent and slskd. Create proxynet and ensure /dev/net/tun exists. Obtain AirVPN WireGuard credentials and start Gluetun first. Wait for its built-in health check to report healthy before starting either client. Traefik labels and loopback UI bindings live here because both clients share this network namespace. No peer ports are published; leave VPN_INPUT_PORTS empty unless explicitly enabling AirVPN forwarding. No router forwarding required.

If Gluetun is recreated, recreate both dependent clients after it is healthy; separate Compose projects cannot use cross-project depends_on. Verify VPN egress and kill switch before use. Persistent data: DOCKER_BASE_PATH/gluetun.

## Configuration

1. Copy the environment file (only if .env does not already exist):
   ```bash
   cp .env.example .env
   ```

2. Edit the `.env` file with your specific values. Keep real credentials out of Git. Set `VPN_SERVER_COUNTRIES` to a comma-separated list of eligible countries, optionally narrow selection with `VPN_SERVER_CITY`, or leave both empty for unrestricted server selection. Gluetun selects eligible AirVPN servers without a server-specific WireGuard configuration file.

3. Deploy the service:
   ```bash
   docker compose up -d
   ```

Configure Arcane as a separate project after review.
