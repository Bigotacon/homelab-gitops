# Gluetun

Independent VPN project for qBittorrent and slskd. Create proxynet and ensure /dev/net/tun exists. Obtain AirVPN WireGuard credentials and start Gluetun first. Wait for its built-in health check to report healthy before starting either client. Traefik labels and loopback UI bindings live here because both clients share this network namespace. No peer ports are published; leave VPN_INPUT_PORTS empty unless explicitly enabling AirVPN forwarding. No router forwarding required.

If Gluetun is recreated, recreate both dependent clients after it is healthy; separate Compose projects cannot use cross-project depends_on. Verify VPN egress and kill switch before use. Persistent data: DOCKER_BASE_PATH/gluetun.

Copy .env.example to .env if absent, fill real values locally, and run `docker compose --env-file .env.example config --quiet` before local `docker compose up -d`. Never commit secrets. Configure Arcane as a separate project after review.
