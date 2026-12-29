# Webtop on demand

One shared LinuxServer Alpine XFCE desktop, 2 CPU cores and 2 GiB RAM, with persistent
`/config`. When stopped, Webtop uses no running-container CPU/RAM. Sablier and
its Docker API proxy remain running. No host ports, GPU, media mounts, Docker
socket or privileged mode. The desktop terminal has elevated rights inside
the container; keep access private to trusted users on LAN/Tailscale.
The upstream default changed to Ubuntu; use the explicit Alpine XFCE release
to retain the agreed lightweight desktop and avoid an unrequested OS change.

## Deploy after approval

Deploy the updated existing Traefik project and standalone [Sablier](../sablier/)
before creating Webtop. Use Arcane Git Sync on main for
`docker/webtop/docker-compose.yml`, with Sync Files enabled and the intended
host environment. Do not create a duplicate project. Webtop has no Compose
profile: Arcane can create it normally. Sablier's external-start handling
stops it again; check the stopped container exists before first access.
Do not delete it while expecting the URL to wake it. A sync/recreate can
interrupt work; plan updates accordingly.

Set shared paths, UID/GID, TZ and domain in Arcane and private project settings:

- WEBTOP_USER: one trusted desktop username.
- WEBTOP_PASSWORD: unique strong password stored privately.
- WEBTOP_AUTH_USERS: matching single htpasswd bcrypt record. Generate locally
  with `htpasswd -nB <username>` and enter the same password when prompted.
  Store the output as a literal secret/variable in Arcane, or single-quote
  the complete record in a local Compose dotenv file to preserve dollar signs.
  Do not paste actual credentials or hashes into Git or public diagnostics.
  Verify a rendered label has the exact hash privately, without logging it.
- WEBTOP_ALLOWED_IPS: comma-separated trusted client CIDRs as seen by Traefik.
  Prefer individual /32 entries; verify the actual source under Tailscale,
  subnet routing or Docker Desktop NAT. Never allow all addresses.

The example values are validation placeholders, not deployable credentials.
The IP allowlist and Traefik HTTP Basic Auth precede the Sablier middleware.
The Authorization header is retained for Webtop's own Basic Auth, so both
layers must use the same username and password. Direct proxynet access is
also protected by Webtop auth. HTTPS terminates at Traefik; do not open router
ports or expose Webtop to the public Internet.

    docker compose --env-file ../../.env --env-file .env config --quiet

Use https://webtop.picaro-house.duckdns.org in production or
https://webtop.dev-picaro-house.duckdns.org in development. Portable URL:
`https://webtop.${TRAEFIK_BASE_DOMAIN}/`.

## Session semantics and verification gate

Traefik 3.8 supports the per-container `traefik.docker.allownonrunning` label,
so stopped containers retain routers/middleware. The plugin uses dynamic
waiting for navigation and blocking for other requests (including WebSockets).
The first authenticated page may refresh or redirect until Traefik discovers
the running backend. An initial 20-second readiness delay is a settling
heuristic, not an HTTP health check. Validate cold boot before deployment.

The plugin's v1.6.0 keepalive implementation holds one counter per middleware
and calls the Sablier poke endpoint every 30 seconds while any request is
open, including WebSockets. Both devices see the same desktop; simultaneous
mouse/keyboard input may conflict. A connected but idle browser keeps the
desktop alive. Closing the final connection allows expiration about 30 minutes
after the last renewal/request (plus expiration polling). Background tab,
reconnect attempts and mobile suspension may affect this. It is **not** a
keyboard/mouse inactivity timer. Stopping releases RAM and closes programs;
saved data persists, open windows and unsaved work are not restored.

Before enabling production, test on disposable local Docker Engine:

1. Deploy Traefik, Sablier and Webtop in that order. Confirm Sablier healthy
   and Webtop exists but is stopped. Verify existing HTTPS routes.
2. Unauthenticated request from allowed IP returns 401 without waking Webtop;
   disallowed IP receives 403; wrong credentials must not wake it.
3. Authenticate and confirm the waiting page, then desktop, without manual
   start; repeat after complete shutdown. Test WebSocket upgrade and rendering.
4. Connect two devices; save a marker under /config and confirm the same
   running desktop on both. Close one and leave the other connected for over
   30 minutes: container must stay running; close the last and wait 30 minutes
   plus polling. Confirm stopped, then reconnect and verify the saved file.
5. From the private Docker API network, verify allowed list/inspect and
   lifecycle operations on a disposable opted-in container; verify forbidden
   create/exec/update/delete requests return 403 without touching production.
   Check unlabeled requests are rejected by Sablier.
6. Verify Arcane sync does not keep resurrecting a stopped container. Disable
   any auto-heal, restart-on-stop or image-update automation for Webtop.
   Verify Sablier restart behavior and document a maintenance window.
7. Verify backup and restore of the persistent directory while Webtop is stopped.

No Uptime Kuma HTTP health check, Homarr availability polling, or synthetic
monitor should target the Webtop URL. A monitor can renew the lease or wake
the desktop. The plugin ignores Kuma/UptimeRobot user agents as a secondary
guard, returning a synthetic 200 only after auth; do not treat it as actual
desktop health. Use a plain Homarr link without availability polling.
Beszel host monitoring can continue; exclude Webtop from any stopped-container
alert or automated recovery rule. Do not exclude Sablier from infrastructure
health monitoring. Configure UI-side rules manually after approval.

Zerobyte already mounts the Docker data root read-only at /docker. Include
the Webtop config directory (normally /docker/webtop/config as seen by
Zerobyte) in the existing OneDrive backup job; verify backup while stopped,
restore matching ownership and verify recovery. Do not back up real secret
values in unencrypted repositories. Only paths under /config are guaranteed
persistent across container recreation.

Rollback: stop Webtop, remove its opt-in integration through an approved Git
revert and sync in dependency-reverse order. Preserve config and backup data.
Do not remove the shared Traefik control network while Sablier is attached.

Sources: [Webtop](https://docs.linuxserver.io/images/docker-webtop/),
[Traefik Docker labels](https://doc.traefik.io/traefik/reference/dynamic-configuration/docker/),
[plugin source and keepalive](https://github.com/sablierapp/sablier-traefik-plugin/tree/v1.6.0).
