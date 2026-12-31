# VPN project

Deploy Gluetun, qBittorrent and slskd together using native Compose include (Compose 2.20.3 or newer). Each service retains its own Compose file. Configure only this project in Arcane; do not deploy the included files independently.

Copy .env.example to .env if absent and populate all values from the existing service environments. Keep secrets out of Git. The parent environment takes precedence over included local defaults. Keep VPN_INPUT_PORTS empty for no VPN peer forwarding.

The G3 provisioning scripts prepare the default host directories. Before deploying,
verify `proxynet`, `/dev/net/tun` and the mounted media UUID. Set `MEDIA_PATH` to the
storage script's exact output. Check that the configured UID/GID can write to
`downloads/music` and `downloads/incomplete/slskd` under that path. On WSL, prepare
the same directories on the intended drive. See [storage setup](../../README.md#5-prepare-and-verify-external-media).

For migration from independent projects, pause downloads, disable their Arcane syncs if configured, validate the new configuration with docker compose config -q from this directory, and verify existing bind mounts match the new environment. Remove only the three old containers (not volumes or host directories) with docker rm -f qbittorrent slskd gluetun. Then run docker compose up -d --wait. Do not run this migration on a production host without approval.

See the [slskd permission troubleshooting guide](slskd/README.md#first-installation-and-permission-troubleshooting) for manual recovery.

Never run targeted Gluetun recreation; use project-wide `docker compose up -d --force-recreate --wait`. Configure Arcane to sync the entire VPN directory and recreate all three containers; verify actual behavior before production.

UI ports remain loopback-only on Gluetun; Traefik routes both UIs. No router forwarding required.

## VPN health monitoring and recovery

Gluetun's read-only HTTP health server listens on port 9999. The published port
binds to `${HOST_LAN_IP:-127.0.0.1}` (the existing shared host-address setting).
For remote monitoring, set HOST_LAN_IP to the G3's reserved private LAN IPv4 in
Arcane before deploying; never use a wildcard bind, publish through Traefik, or
forward port 9999 on the router. Restrict access to trusted LAN clients using
existing network/firewall policy (a LAN bind alone is not a Pi-only ACL).
Do not open the Gluetun control API or change VPN-side forwarding.

In Uptime Kuma on the Pi, add an HTTP monitor for
`http://<G3-LAN-IP>:9999/` (HTTP 200, interval 60 seconds, 3 retries) and
send failures to infrastructure alerts. Monitor qBittorrent and slskd separately
via their existing HTTPS routes from a client that can resolve/reach them.

The application health checks retain their existing local UI probes and also
require a response from the local Gluetun health server. A reachable server
returning an HTTP error during a normal tunnel recovery is not itself a reason
to restart the download apps. A missing server (such as the stale network
namespace after an independent Gluetun restart) fails the application probes.
Gluetun's existing VPN health check and internal tunnel recovery remain intact.

After approved project-wide deployment, verify all three container network
namespace IDs match, existing Web UIs work, and the Pi receives HTTP 200 from
port 9999. Test the new checks and recovery during a maintenance window before
enabling automatic restart. In Arcane's native Auto-Heal settings, opt in
only qBittorrent and slskd for this test (preserving unrelated deliberate
allowlist entries); keep Gluetun excluded from independent Auto-Heal. Do not
enable blanket auto-healing. Confirm the restarted apps share Gluetun's active
namespace and that VPN protection remains enabled before resuming downloads.
If automatic recovery fails, use the project-wide recovery documented above.
No watchdog, extra container or background script is required.
