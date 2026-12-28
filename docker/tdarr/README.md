# Tdarr on the G3

Compare offline HEVC compression with original playback on the 500 GB media drive. Jellyfin continues serving the original files independently. Compose runs the server and its internal node. Configure the library, schedule and flow in Tdarr after deployment.

## Setup

- Production https://tdarr.picaro-house.duckdns.org and development https://tdarr.dev-picaro-house.duckdns.org use https://tdarr.${TRAEFIK_BASE_DOMAIN} via Traefik on external proxynet. Only the UI on 8265 is routed. Neither 8265 nor the server API on 8266 is published on the host.
- Verify the Intel render device with `ls -l /dev/dri/renderD128` and set TDARR_RENDER_GID from `stat -c %g /dev/dri/renderD128`. This is a Linux Intel deployment. On Docker Desktop without that device, validate Compose only.
- Supply the example variables through Arcane using the correct host values. Verify MEDIA_PATH is mounted, movies and tvshows exist, and create a separate empty tdarr-pilot directory under it writable by PUID/PGID. Never use hard links to originals. Verify space on both drives for a full copy, temporary encode and result. Under DOCKER_BASE_PATH/tdarr prepare server, configs, logs and cache for the same user.
- Validate with `docker compose --env-file .env.example -f docker-compose.yml config --quiet`. After approval, sync docker/tdarr/docker-compose.yml from main via Arcane. Restrict initial access to the operator, register the first admin immediately and verify signed-out access is blocked. Check the UI over LAN and Tailscale, internal node connection and GPU access. Monitor the HTTPS UI in Kuma and resource use in Beszel.

## One-file trial

1. Leave workers paused while configuring. Copy one high-bitrate 1080p SDR H.264 movie or episode into tdarr-pilot. The original /data/movies and /data/tvshows mounts are read-only. Use only /data/tdarr-pilot as the test library and /temp as cache. Disable folder watching and automatic scans. Review and remove any unwanted default processing steps.
2. In Flows use Input File, an H.264 codec check, FFmpeg Command Start, Set Video Encoder (HEVC, Intel QSV), Execute and a health check. Keep other streams on copy, preserve resolution, frame rate, languages, flags and chapters. Use MKV for compatible streams. Skip already efficient HEVC/AV1, HDR, Dolby Vision, 4K and low-bitrate sources in this trial. Only allow replacement of the disposable copy. Review the generated command before scaling up.
3. Scan manually. Schedule one GPU transcode worker off-hours with zero CPU transcode workers. Verify hevc_qsv in the job report. Pause if software fallback, playback buffering or disk pressure occurs.
4. Compare size, duration, streams and seeking against the untouched original. Check dark scenes, motion, gradients, subtitles and Yamaha audio through the onn 4K and Samsung TV using an isolated Jellyfin test library or a local player. Confirm Direct Play when using Jellyfin. HEVC re-encoding is lossy. Reject visible degradation or marginal savings. No original storage is reclaimed during this trial.

## Recovery and monitoring

Stop workers and quiesce Tdarr for encrypted Zerobyte backups of server and configs. Exclude cache and logs. Verify an isolated restore and independent media backups before considering library writes. Roll back via Arcane stop and reviewed Git revert. Git cannot restore overwritten media.

For Homarr, start with the HTTPS shortcut. Verify authenticated API compatibility before adding a transcoding widget. Report optimization separately from Jellyfin availability.

[Docker guide](https://docs.tdarr.io/docs/installation/docker/run-compose/) · [Authentication](https://docs.tdarr.io/docs/other/authentication/)
