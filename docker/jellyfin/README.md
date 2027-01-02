# Jellyfin

Use https://jellyfin.${TRAEFIK_BASE_DOMAIN} (development https://jellyfin.dev-picaro-house.duckdns.org).
Both configurations use external proxynet, the same media mounts and the same
persistent ${DOCKER_BASE_PATH}/jellyfin/library configuration. Keep that directory
in encrypted backups. The default docker-compose.yml works without GPU access
on Docker Desktop and WSL.

## Downloaded video library

Provision `MEDIA_PATH/videos` on the verified mounted media disk before
merging or syncing (see [MeTube setup and migration](../metube/README.md)).
The read-only mount at `/data/videos` is inherited by both Compose entry
points. It deliberately excludes the MeTube audio and incomplete directories.

After the existing Jellyfin project is synced, go to Dashboard → Libraries →
Add Media Library. Select Home Videos and Photos, name it YouTube (or Videos),
and enter `/data/videos`. Enable real-time monitoring and leave online movie
metadata providers disabled. Use frame extraction/local images as desired;
do not enable writing metadata to the read-only media folder. Verify the
library is visible to the intended Jellyfin users and test a completed video
on the target clients. If necessary, run a library scan after download
completion. Library settings and user access are configured in the UI, not
by Arcane. No change to the existing Movies, TV Shows or Music libraries.

## Enable Intel Quick Sync on homelab-prod

1. Verify the Intel render device and read its numeric group on the G3.

   ```bash
   hostname
   ls -l /dev/dri/
   cat /sys/class/drm/renderD128/device/vendor
   stat -c %g /dev/dri/renderD128
   ```

   Proceed only if the device exists and the vendor is Intel (0x8086).
   Use the last command's result for JELLYFIN_RENDER_GID in the existing
   Arcane project. Keep PUID and PGID unchanged.
2. After merge, point the existing Jellyfin Git Sync project at
   docker/jellyfin/compose.qsv.yml on main. This entry point extends the
   default file. Keep both files together and confirm the preview resolves
   the inherited image, mounts, health check and routing before redeploying.
   Keep the project name unchanged. Do not start a second instance.
   Schedule recreation between streams.
3. Check container health and access as the LinuxServer application user.

   ```bash
   docker inspect --format '{{.State.Health.Status}}' jellyfin
   docker exec --user abc jellyfin sh -ec 'test -r /dev/dri/renderD128 && test -w /dev/dri/renderD128 && echo accessible'
   ```

4. In Dashboard → Playback → Transcoding select Intel QuickSync (QSV),
   keep hardware encoding enabled and save. Enable decoding only for
   supported codecs. Leave tone mapping unchanged for the initial test.
5. On an iPhone play a high-bitrate SDR video and lower playback quality
   until the dashboard reports video transcoding. Verify smooth playback
   and a QSV output encoder such as h264_qsv in the newest FFmpeg transcode
   log with advancing frames and no fallback. Build flags alone prove nothing.
   Restore original quality and check normal TV playback too.

## Rollback

Select None for hardware acceleration and save. Restore the original
docker/jellyfin/docker-compose.yml path in the same Arcane project and sync.
If startup failed, restore the path first. Check health and playback.
