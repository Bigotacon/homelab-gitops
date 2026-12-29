# code-server on demand

Browser-based VS Code for the production G3 and local Docker Desktop/WSL
development. One persistent single-user workspace, with Git and terminal
access inside the container. Limits: 2 CPU cores and 2 GiB RAM. When stopped,
code-server has no running-container CPU/RAM usage. Sablier and its API proxy
remain running; disk data and the pulled image remain.

Production: https://code-server.picaro-house.duckdns.org

Development: https://code-server.dev-picaro-house.duckdns.org

Portable URL: `https://code-server.${TRAEFIK_BASE_DOMAIN}/`.

## Prerequisites and rollout

**Depends on the shared [Sablier infrastructure](../sablier/).**
Verify the installed Traefik, Sablier and plugin versions against the
repository's pinned configuration and complete local acceptance before deployment.
Deploy updated Traefik first, then standalone [Sablier](../sablier/), then
code-server as a separate Arcane Git Sync on main after approval. Webtop is
optional: each app has its own group, router and timer. No additional
Sablier instance or Docker permissions are needed. Use Sync Files as
documented by Sablier and avoid duplicate projects.

Set the shared host environment in Arcane (DOCKER_BASE_PATH, PUID, PGID,
TZ, TRAEFIK_BASE_DOMAIN) and provide private, per-project values:

- CODE_SERVER_PASSWORD: unique strong password for code-server's login form.
Examples are placeholders for validation only. No separate Traefik
authentication or IP allowlist variables are required. Remove obsolete
CODE_SERVER_AUTH_USERS and CODE_SERVER_ALLOWED_IPS from Arcane if previously
configured. Requests trigger Sablier before code-server's native password
login (cookie session). Anyone who can reach the wake URL can start the
container; access to the IDE and direct proxynet access still require the
native password. Verify LAN/Tailscale-only reachability before deployment.
Do not commit secrets or open router ports. No SSO, published ports,
privileged mode, host Docker socket, media mounts, or sudo password;
no host administration.

    docker compose --env-file ../../.env --env-file .env config --quiet

Arcane creates the container normally; Sablier's external-start handling
stops it again. It must exist (not be deleted) to wake. Do not run plain
Compose up alongside Arcane; sync/recreation can interrupt active work.

## Workspace and backups

Only `/config` is persistent, backed by
`${DOCKER_BASE_PATH}/code-server/config`. The LinuxServer image initializes
workspace, extensions, editor data and SSH directories inside that mount.
Clone your projects into /config/workspace, not Arcane's managed checkout.
Use a least-privilege Git credential and do not mount host SSH keys or the
host's GitOps configuration. Tools installed outside /config may disappear
on recreation; no custom Docker mods or extra toolchains are included.

Zerobyte already mounts the Docker data root read-only at /docker. Include
/docker/code-server/config in the encrypted OneDrive backup job; this may
contain source code, .ssh and Git credentials, so restrict backup access.
Verify backup and restore with code-server stopped and restore ownership.
Git commits are an additional safeguard, not a backup of uncommitted work.

## Lifecycle and acceptance

Traefik retains the router for a stopped container via the opt-in Docker
label. Sablier waits for Docker health, which checks code-server's native
/healthz locally on port 8443 without generating traffic through Traefik.
The check only establishes HTTP readiness, not login or editor usability.
The plugin shows a dynamic waiting page for navigation and blocks other
requests for up to two minutes. Fail-open is disabled.

Sablier 30-minute sessions are renewed every 30 seconds by the plugin
while any request (including an editor WebSocket) remains open. A connected
but idle editor can stay awake; this is not a keyboard inactivity timer.
Multiple devices use the same container and saved files, but separate
browser editor windows, not a collaborative live editing session. Avoid
simultaneous edits to the same file; terminals and unsaved buffers are not
guaranteed to survive stop/recreate. Background jobs alone do not keep the
lease alive. Save and commit before leaving; use a different approved
service for unattended jobs. Mobile suspension/reconnections can change
the expiration time. Sablier restarts stop opted-in active containers.

Before production approval, exercise on a disposable local Docker Engine:

1. Confirm #131 prerequisites: plugin loads, Sablier healthy, existing
   routes unaffected, code-server container exists and is stopped.
2. From a trusted network, confirm cold start can begin before login.
   Verify native code-server login and HTTPS Secure cookie; invalid or
   absent credentials must not grant IDE access. Direct backend access
   must still require the app password. Untrusted networks must not be
   able to reach the wake URL.
3. Confirm /healthz becomes healthy and IDE and terminal WebSockets connect;
   verify Git and an extension install. Repeat after complete shutdown.
4. Wake code-server alone; Webtop stays stopped. Wake Webtop separately and
   confirm neither application's lease renewal keeps the other alive.
5. Connect iPad/iPhone and another browser; verify saved workspace files
   appear on both. Close one while leaving the other connected for over
   30 minutes; container stays running. Close all connections and wait
   30 minutes plus polling after last renewal; verify stopped, reconnect,
   confirm files, settings and extensions persist. Check mobile suspension.
6. Confirm sync does not continuously restart a stopped app, and test
   encrypted backup/restore. Verify no host ports/Docker socket are exposed.
   Test simultaneous workload pressure before approving both on the G3.

No Uptime Kuma URL probe, Homarr availability polling or synthetic check
may target the wake URL. Add only a plain dashboard link; ignore Kuma and
UptimeRobot user agents as a secondary guard, not a health signal.
Beszel host monitoring continues; exclude this container from stopped-state
alerts and Arcane Auto-Heal or any restart-on-stop/image-update automation.
Watchtower exclusion is explicit. Monitor shared Sablier itself normally.
Configure these UI-side exclusions manually after approval.

Rollback: stop code-server, revert its approved Git changes and sync.
Preserve workspace/backups; keep shared Traefik and Sablier for Webtop or
other consumers.

## Upstream

- [LinuxServer 4.151.0-ls387](https://github.com/linuxserver/docker-code-server/releases/tag/4.151.0-ls387)
- [Image configuration](https://docs.linuxserver.io/images/docker-code-server/)
- [code-server health and heartbeat](https://coder.com/docs/code-server/FAQ)
- [Sablier provider](https://github.com/sablierapp/sablier/tree/v1.22.2/pkg/provider/docker)
- [Traefik plugin](https://github.com/sablierapp/sablier-traefik-plugin/tree/v1.6.0)
