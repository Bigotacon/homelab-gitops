# Webtop on demand

One shared LinuxServer Alpine XFCE desktop, 2 CPU cores and 2 GiB RAM, with persistent
`/config`. When stopped, Webtop uses no running-container CPU/RAM. Sablier and
its Docker API proxy remain running. The shared media directory is mounted
read/write at `/media`. No host ports, GPU, Docker socket or privileged mode. The desktop terminal has elevated rights inside
the container; keep access private to trusted users on LAN/Tailscale.
The upstream default changed to Ubuntu; use the explicit Alpine XFCE release
to retain the agreed lightweight desktop and avoid an unrequested OS change.

## Deploy after approval

Deploy the updated existing Traefik project and standalone [Sablier](../sablier/)
before creating Webtop. Create the dedicated bridge once with
`docker network create webtop-storage` (or the configured
`WEBTOP_STORAGE_NETWORK` name) before syncing/redeploying Webtop. Use Arcane Git Sync on main for
`docker/webtop/docker-compose.yml`, with Sync Files enabled and the intended
host environment. Do not create a duplicate project. Webtop has no Compose
profile: Arcane can create it normally. Sablier's external-start handling
stops it again; check the stopped container exists before first access.
Do not delete it while expecting the URL to wake it. A sync/recreate can
interrupt work; plan updates accordingly.

Set shared paths, UID/GID, TZ and domain in Arcane and private project settings:

- MEDIA_PATH: existing host media directory (`/mnt/media` on production,
  or the development media path on Docker Desktop). Verify the production
  SSD is mounted with `findmnt --mountpoint /mnt/media` before deployment.
  The bind mount does not create a missing directory.

- WEBTOP_USER: one trusted desktop username.
- WEBTOP_PASSWORD: unique strong password stored privately.
The example values are validation placeholders, not deployable credentials.
No separate Traefik authentication or IP allowlist variables are required.
Remove obsolete WEBTOP_AUTH_USERS and WEBTOP_ALLOWED_IPS from Arcane if
previously configured. Requests trigger Sablier before Webtop's native
Basic Auth challenge. Anyone who can reach the wake URL can start the
container; they still need the native Webtop credentials to access the
desktop. Direct proxynet access also requires native authentication.
HTTPS terminates at Traefik. Verify LAN/Tailscale-only reachability before
deployment; do not open router ports or expose Webtop to the public Internet.

    docker compose --env-file ../../.env --env-file .env config --quiet

Use https://webtop.picaro-house.duckdns.org in production or
https://webtop.dev-picaro-house.duckdns.org in development. Portable URL:
`https://webtop.${TRAEFIK_BASE_DOMAIN}/`.

## Media files

In the XFCE file manager (Thunar), press Ctrl+L and enter `/media`.
Bookmark it with Ctrl+D. Copies, renames, moves and deletes act directly on
shared media used by the other applications. Pay particular attention to
active downloads and Syncthing folders. Media access uses host filesystem
permissions; do not change ownership recursively to work around errors.
Keep the desktop restricted to trusted users and do not expose host root,
Docker data or the Docker socket. Back up important media separately.

## Network file access

The pinned LinuxServer universal-package-install mod installs Alpine GVfs
WebDAV/SMB backends and OpenSSH client at startup. The package list is
configurable through `WEBTOP_NETWORK_PACKAGES`. Native installation can
extend cold-start time and depends on the Alpine package repositories.
The mod uses a published commit tag; OS packages come from the pinned
image's Alpine repositories. No host network mode or additional published
ports are needed. Webtop uses `proxynet` explicitly for Traefik routing.

In Thunar press Ctrl+L, enter the location, and Ctrl+D to bookmark.

| Destination | Example URI |
| --- | --- |
| OneDrive | `dav://rclone-onedrive:8080/` |
| Windows gaming PC | `smb://GAMING-PC/Share` |
| Raspberry Pi | `sftp://bigotacon@192.168.1.172/` |
| G3 | `sftp://bigotacon@192.168.1.187/` |

Replace Windows examples with a real authenticated share; use the LAN IP
if discovery fails. Windows SMB sharing/firewall and SSH/SFTP on Linux
must already be enabled. Verify SSH host keys, use normal host credentials
and limit access with filesystem permissions. No device addresses or logins
are required in Compose. Deploy the independent
[OneDrive project](../rclone-onedrive/) for cloud access. Both projects
must use the same `WEBTOP_STORAGE_NETWORK` on the Docker host.

After redeploy verify `docker exec webtop apk info -e gvfs-dav gvfs-smb openssh-client-default`
and test Thunar connections, disposable file copies in both directions,
HTTPS routing and cold wake after Sablier shutdown. Direct addresses are
sufficient; automatic network discovery is optional.

## Session semantics and verification gate

Traefik 3.8 supports the per-container `traefik.docker.allownonrunning` label,
so stopped containers retain routers/middleware. The plugin uses dynamic
waiting for navigation and blocking for other requests (including WebSockets).
The first page may refresh or redirect until Traefik discovers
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
2. From a trusted network, a request may wake Webtop before native login.
   Verify unauthenticated or invalid credentials cannot access the desktop
   after wake, and untrusted networks cannot reach the wake URL.
3. Confirm the waiting page, then authenticate to the desktop without manual
   start; repeat after complete shutdown. Test WebSocket upgrade and rendering.
4. Verify `/media` displays the expected existing files and create, read and
   remove a disposable marker in a designated writable test directory. Confirm
   the marker is visible on the host; never modify existing media for this test.
5. Connect two devices; save a marker under /config and confirm the same
   running desktop on both. Close one and leave the other connected for over
   30 minutes: container must stay running; close the last and wait 30 minutes
   plus polling. Confirm stopped, then reconnect and verify the saved file.
6. From the private Docker API network, verify allowed list/inspect and
   lifecycle operations on a disposable opted-in container; verify forbidden
   create/exec/update/delete requests return 403 without touching production.
   Check unlabeled requests are rejected by Sablier.
7. Verify Arcane sync does not keep resurrecting a stopped container. Disable
   any auto-heal, restart-on-stop or image-update automation for Webtop.
   Verify Sablier restart behavior and document a maintenance window.
8. Verify backup and restore of the persistent directory while Webtop is stopped.

No Uptime Kuma HTTP health check, Homarr availability polling, or synthetic
monitor should target the Webtop URL. A monitor can renew the lease or wake
the desktop. The plugin ignores Kuma/UptimeRobot user agents as a secondary
guard, returning a synthetic 200 without reaching the desktop; do not treat it as actual
desktop health. Use a plain Homarr link without availability polling.
Beszel host monitoring can continue; exclude Webtop from any stopped-container
alert or automated recovery rule. Do not exclude Sablier from infrastructure
health monitoring. Configure UI-side rules manually after approval.

Zerobyte already mounts the Docker data root read-only at /docker. Include
the Webtop config directory (normally /docker/webtop/config as seen by
Zerobyte) in the existing OneDrive backup job; verify backup while stopped,
restore matching ownership and verify recovery. Do not back up real secret
values in unencrypted repositories. Files under `/config` and the host-backed `/media` persist across container
recreation. Files in the container's writable layer may be lost.

Rollback: stop Webtop, remove its opt-in integration through an approved Git
revert and sync in dependency-reverse order. Preserve config and backup data.
Do not remove the shared Traefik control network while Sablier is attached.

Sources: [Webtop](https://docs.linuxserver.io/images/docker-webtop/),
[Traefik Docker labels](https://doc.traefik.io/traefik/reference/dynamic-configuration/docker/),
[plugin source and keepalive](https://github.com/sablierapp/sablier-traefik-plugin/tree/v1.6.0).
