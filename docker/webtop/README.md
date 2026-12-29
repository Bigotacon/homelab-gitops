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
before creating Webtop. Use the existing external `proxynet` bridge.
Use Arcane Git Sync on main for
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
WebDAV/SMB backends and the OpenSSH client at startup. The optional network
package list is configurable through `WEBTOP_NETWORK_PACKAGES`; Compose also
always adds `gvfs-goa` and `gnome-control-center` for native OneDrive support.
Existing Arcane overrides of the optional list do not need modification.
The pinned Alpine XFCE image already contains GVfs's OneDrive backend,
Microsoft Graph, GNOME Online Accounts and GNOME Keyring.

Package installation may extend initial startup or startup after recreation
and depends on the image's Alpine repositories. No custom image, host network
mode, extra container, additional published ports or FUSE device is needed for
Thunar/GIO access. Webtop uses `proxynet` for Traefik and outbound connectivity.

In Thunar press Ctrl+L, enter the location, and Ctrl+D to bookmark.

| Destination | Example URI |
| --- | --- |
| OneDrive | Online Accounts volume or `onedrive://account@example.com/OneDrive` |
| Windows gaming PC | `smb://GAMING-PC/Share` |
| Raspberry Pi | `sftp://bigotacon@192.168.1.172/` |
| G3 | `sftp://bigotacon@192.168.1.187/` |

Replace Windows examples with a real authenticated share; use the LAN IP
if discovery fails. Windows SMB sharing/firewall and SSH/SFTP on Linux
must already be enabled. Verify SSH host keys, use normal host credentials
and limit access with filesystem permissions. No device addresses or logins
are required in Compose.

### Native OneDrive setup

1. Open a terminal in the Webtop desktop session (not a root SSH shell):

       XDG_CURRENT_DESKTOP=GNOME gnome-control-center online-accounts

2. Select Microsoft 365 even for a personal Microsoft account. Leave the
   organization-account option off for personal accounts. Complete the
   browser sign-in and allow the GNOME OAuth handler to open.
3. Accept the prompt to create a password-protected persistent keyring.
   Do not decline or configure an empty password. Enable Files, and disable
   other account services if not needed. If a keyring prompt was previously
   declined and credentials are missing, remove and re-add the account in
   Online Accounts; this disconnects the local account, not cloud files.
4. Open Thunar, select the account volume, open OneDrive and bookmark the
   desired folder. Use copy rather than move for active media or emulator saves.

No host port forwarding or separate WebDAV login is needed. Keep Microsoft
credentials and the keyring password private; do not put them in Arcane or Git.
The keyring and account configuration persist under `/config`. If the keyring
is locked on wake-up, unlock it in Webtop when prompted. Reauthentication may
be required after token expiry, revocation or disaster recovery.

### Verify after redeploy

Check the packages and backend:

    docker exec webtop apk info -e gvfs-dav gvfs-smb openssh-client-default gvfs-goa gnome-control-center
    docker exec webtop test -x /usr/libexec/gvfs/gvfsd-onedrive

Test the account in Thunar or run GIO from the existing graphical user's
session. For SSH diagnostics, run as `abc` with `HOME=/config` and obtain the
D-Bus session address from the running XFCE session. Do not print account
configuration, environment dumps, keyring contents or private file listings.

Verify a disposable upload and download with byte-for-byte comparison and
delete only the test file. Check HTTPS routing and cold wake after Sablier
shutdown, including whether the keyring needs unlocking. A GVfs peer-to-peer
warning followed by successful session-bus fallback is not a reason to add
container privileges. Test Thunar bookmarks and SMB/SFTP independently.
Uploads in progress may be interrupted when Webtop stops; keep a browser
session open until transfers complete and verify the cloud copy before
deleting any local original.

### Retire the old OneDrive WebDAV project

This change removes the standalone `rclone-onedrive` project from Git and
detaches Webtop from the dedicated `webtop-storage` bridge. Git removal does
not guarantee Arcane deletes an existing project or container.

After approval, verify there are no in-flight/queued uploads in the old
rclone service. Disable its Git Sync and stop it if it was deployed. Sync
and recreate the existing Webtop project, preserving its `/config` bind
mount and any existing Arcane secrets. Verify native OneDrive and the cold
wake again before deleting the obsolete Arcane project/container; do not
delete its configuration or cache until pending uploads and recovery needs
are accounted for. Remove obsolete `WEBTOP_STORAGE_NETWORK` and the retired
project's WebDAV variables. Remove the dedicated bridge only after verifying
it has no remaining users. If the old project was never deployed, no
container cleanup is needed.

This retirement applies only to Webtop's former file-access bridge.
Keep the host rclone tooling, Zerobyte's separate OneDrive remote and
backup repository untouched. Roll back with an approved Git revert and
Arcane sync, retaining the old rclone configuration until the cutover
has been verified.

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

Zerobyte already mounts the Docker data root read-only at /docker. Verify an
existing encrypted backup job covers `/docker/webtop/config`, or configure a
separate job in Zerobyte while Webtop is stopped. Include hidden account and
keyring directories (`.config/goa-1.0` and `.local/share/keyrings`) and desktop
bookmarks in the backup. Treat this as sensitive data; keep the repository
password and keyring password separately recoverable, never in Git. Verify
backup and a disposable restore with matching ownership and permissions.
A fresh machine installs packages through Arcane Git Sync; restore the
persistent config before starting Webtop and reauthenticate if necessary.
Files under `/config` and the host-backed `/media` persist across container
recreation. Files in the container's writable layer may be lost. The backup
job and a host-loss recovery have not been verified by the Compose change.

Rollback: stop Webtop, remove its opt-in integration through an approved Git
revert and sync in dependency-reverse order. Preserve config and backup data.
Do not remove the shared Traefik control network while Sablier is attached.

Sources: [Webtop](https://docs.linuxserver.io/images/docker-webtop/),
[Traefik Docker labels](https://doc.traefik.io/traefik/reference/dynamic-configuration/docker/),
[plugin source and keepalive](https://github.com/sablierapp/sablier-traefik-plugin/tree/v1.6.0).
