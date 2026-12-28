# Tdarr on the G3

Tdarr optimizes existing movie and TV files to reclaim space on the media drive. Compose runs the server and its internal node using the G3 Intel GPU. Both libraries are writable so successful jobs can replace their source files. Configure the libraries, schedule and flows in Tdarr after deployment.

## Setup

- Production https://tdarr.picaro-house.duckdns.org and development https://tdarr.dev-picaro-house.duckdns.org use https://tdarr.${TRAEFIK_BASE_DOMAIN} via Traefik on external proxynet. Only the UI on 8265 is routed. Neither 8265 nor the server API on 8266 is published on the host.
- Verify the Intel render device with `ls -l /dev/dri/renderD128` and set TDARR_RENDER_GID from `stat -c %g /dev/dri/renderD128`. This is a Linux Intel deployment. On Docker Desktop without that device, validate Compose only.
- Supply the example variables through Arcane using the correct host values. Verify MEDIA_PATH is mounted and movies and tvshows exist and are writable by PUID/PGID. Verify sufficient temporary space on both drives for the largest queued encode and its result. Under DOCKER_BASE_PATH/tdarr prepare server, configs, logs and cache for the same user.
- Validate with `docker compose --env-file .env.example -f docker-compose.yml config --quiet`. After approval, sync docker/tdarr/docker-compose.yml from main via Arcane. Restrict initial access to the operator, register the first admin immediately and verify signed-out access is blocked. Check the UI over LAN and Tailscale, internal node connection and GPU access. Monitor the HTTPS UI in Kuma and resource use in Beszel.

## Library and compression configuration

- Create movie and TV libraries using /data/movies and /data/tvshows. Use /temp as the transcode cache. No separate media directory is required.
- Recommend HEVC (Intel QSV) for inefficient H.264 video, preserving source resolution, frame rate, audio, subtitles, languages, flags and chapters. Avoid unnecessary re-encoding or upscaling. Retain HDR and Dolby Vision metadata when processing those formats; use a compatible flow and verify playback before enabling it. No codec, resolution or HDR restrictions are imposed by Compose.
- Configure Tdarr's native flows and library scanning for existing and newly imported files. Review default processing steps and the generated FFmpeg command before starting workers. Add output health and size checks before replacing a source file; retain the original if encoding fails or savings are insufficient.
- Start with one GPU transcode worker during off-hours and zero CPU transcode workers. Verify hevc_qsv in the job report. Pause if software fallback, Jellyfin buffering or disk pressure occurs, and expand throughput as capacity allows.
- Check initial results on the onn 4K, Samsung TV and Yamaha audio setup. Compare file size, playback quality, audio, subtitles, duration and seeking against a retained reference. HEVC re-encoding is lossy.
- Do not process active download directories. If a library file is hard-linked to a torrent, ensure the replacement flow creates a new file instead of modifying the shared inode and verify the torrent remains intact. Replacing a hard-linked library file may not reclaim the original space while its download copy exists.

## Recovery and monitoring

Stop workers and quiesce Tdarr for encrypted Zerobyte backups of server and configs. Exclude cache and logs. Verify configuration restore procedures and maintain recoverable originals for important media before lossy conversion. Replacing source files is destructive; the writable mounts allow normal in-place library optimization. Git and configuration backups cannot recover original media. Roll back the application via Arcane stop and reviewed Git revert.

For Homarr, start with the HTTPS shortcut. Verify authenticated API compatibility before adding a transcoding widget. Report optimization separately from Jellyfin availability.

[Docker guide](https://docs.tdarr.io/docs/installation/docker/run-compose/) · [Authentication](https://docs.tdarr.io/docs/other/authentication/)
