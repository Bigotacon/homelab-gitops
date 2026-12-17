# slskd

Independent project; requires a running, healthy container named gluetun. Uses container:gluetun exclusively; do not add networks or ports. Access https://slskd.<base-domain> or localhost:5030 through Gluetun. Create writable music and incomplete/slskd directories under MEDIA_PATH/downloads. Set separate Soulseek and UI credentials. Sharing is not configured. SLSKD_PORT is a listening port, not a forwarding rule. Recreate this client after Gluetun is recreated. Data persists under DOCKER_BASE_PATH/slskd. Verify VPN egress and UI; in-image health probe not verified.

Copy .env.example to .env if absent, fill real values locally, and run `docker compose --env-file .env.example config --quiet` before local `docker compose up -d`. Never commit secrets. Configure Arcane as a separate project after review.
