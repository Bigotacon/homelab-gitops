# OneDrive file access for Webtop

Rclone provides read/write WebDAV access to OneDrive in Thunar, including
drag-and-drop. This independent Arcane project remains running when Sablier
stops Webtop so queued uploads can finish. No published host ports, public
Traefik route, FUSE mounts, Docker socket or elevated capabilities. Only
Webtop and rclone should join the dedicated bridge, which permits outbound
Internet access for Microsoft API calls. HTTP Basic Auth traffic is plain
HTTP inside the trusted Docker bridge; never expose this endpoint publicly
or attach unrelated containers.

## Prepare before deployment and before merging the Webtop change

1. Create the dedicated bridge on each target Docker host:
   `docker network create webtop-storage`. Use the same network name in both
   projects (`WEBTOP_STORAGE_NETWORK` defaults to webtop-storage).
2. Create the existing host directories under DOCKER_BASE_PATH, owned by
   the configured PUID/PGID. Production example:

       sudo install -d -m 0700 -o 1000 -g 1000 /docker/rclone-onedrive/config /docker/rclone-onedrive/cache

   Adapt paths and ownership for development. Missing directories are not
   auto-created.
3. Configure a dedicated remote using the pinned container. Production example:

       docker run --rm -it --user 1000:1000 \
         --mount type=bind,source=/docker/rclone-onedrive/config,target=/config/rclone \
         rclone/rclone:1.76.1@sha256:62dae32d3bf7a5d665b6bdb184ae8a154f94a4ef3481de0172d9f25768166134 \
         config --config /config/rclone/rclone.conf

   Choose Microsoft OneDrive and name the remote `onedrive`. For a headless
   host, decline automatic browser authentication and follow rclone's
   instructions to run `rclone authorize "onedrive"` on a trusted device with
   the same rclone version. Complete Microsoft login privately. Verify the
   selected drive using the same container/mount and `lsd onedrive:`.
   Do not reuse Zerobyte's backup credentials or expose its backup directory.
4. In Arcane, use Pull Git Sync on main for
   `docker/rclone-onedrive/docker-compose.yml` with Sync Files enabled.
   Set the shared paths, PUID/PGID and TZ, and the private project variables:

   - ONEDRIVE_REMOTE: `onedrive:` or `onedrive:Webtop` for an existing subfolder.
   - ONEDRIVE_WEBDAV_USER: local WebDAV username.
   - ONEDRIVE_WEBDAV_PASSWORD: unique strong local password.
   - WEBTOP_STORAGE_NETWORK: optional name matching Webtop.

   Never use example passwords. Keep the config writable for OAuth refresh.
   For development prefer a separate test remote or folder.

## Access and verification

Update the existing Webtop project after creating the network. In Thunar
open `dav://rclone-onedrive:8080/`, enter the WebDAV credentials and bookmark
with Ctrl+D. No public friendly URL is intended. See the
[Webtop docs](../webtop/) for Windows and Pi connections.

- Test that valid credentials work and anonymous and invalid logins fail.
- Copy a disposable file from /media to OneDrive. Confirm it appears on
  the OneDrive website, copy it back, compare, and remove the test file.
  Prefer copying live Syncthing saves rather than moving them.
- Close Webtop until Sablier stops it. Confirm rclone stays running,
  pending uploads finish, and bookmarks persist on reopening.
- Check upload errors and token refresh. The persistent VFS cache uses
  a 5 GiB soft size target and a 5 GiB minimum free-space target. Active
  and pending files may exceed these targets. Monitor disk usage and avoid
  huge transfers; wait until uploads complete before maintenance.
- Confirm Webtop HTTPS still routes through proxynet, and rclone has no
  published ports. Monitor rclone independently of sleeping Webtop.

Keep OAuth config private with filesystem permissions and only use
encrypted, access-controlled backups. Exclude the VFS cache from normal
backups; don't delete pending write data. Roll back by reverting the Git
changes after uploads finish. Preserve config and do not remove the bridge
until both projects are detached.

Sources: [rclone OneDrive](https://rclone.org/onedrive/),
[rclone WebDAV](https://rclone.org/commands/rclone_serve_webdav/),
[rclone Docker Hub](https://hub.docker.com/r/rclone/rclone/tags).
