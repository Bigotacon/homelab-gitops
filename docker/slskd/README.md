# slskd

Independent project; requires a running, healthy container named gluetun. Uses container:gluetun exclusively; do not add networks or ports. Access https://slskd.<base-domain> or localhost:5030 through Gluetun. Create writable music and incomplete/slskd directories under MEDIA_PATH/downloads. Set separate Soulseek and UI credentials. Sharing is not configured. SLSKD_PORT is a listening port, not a forwarding rule. Recreate this client after Gluetun is recreated. Data persists under DOCKER_BASE_PATH/slskd. Verify VPN egress and UI; in-image health probe not verified.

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
