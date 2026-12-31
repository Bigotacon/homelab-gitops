# Tdarr on the G3

Tdarr optimizes existing movie and TV files to reclaim space on the media drive. Compose runs the server and its internal node using the G3 Intel GPU. The existing movie and TV mounts remain writable, but Phase 1 starts on isolated test copies. Phase 1 remains the local pilot. Phase 2 adds a manually configured Windows mapped node over restricted host-native SMB, without an extra container or custom encoding plugin. Configure the flow, libraries and workers through the native Tdarr UI after deployment.

## Setup

- Production https://tdarr.picaro-house.duckdns.org and development https://tdarr.dev-picaro-house.duckdns.org use https://tdarr.${TRAEFIK_BASE_DOMAIN} via Traefik on external proxynet. Only the UI on 8265 is routed. The UI is not bound directly to the host; the node API on 8266 is published to loopback only for a private tunnel. See [Phase 2 remote node setup](remote-node.md).
- Verify the Intel render device with `ls -l /dev/dri/renderD128` and set TDARR_RENDER_GID from `stat -c %g /dev/dri/renderD128`. This is a Linux Intel deployment. On Docker Desktop without that device, validate Compose only.
- Supply the example variables through Arcane using the correct host values. Verify MEDIA_PATH is mounted and movies and tvshows exist and are writable by PUID/PGID. Create the isolated `MEDIA_PATH/tdarr-pilot` directory on the verified mounted media disk before Arcane sync (see Phase 1 below). Verify sufficient temporary space on both drives for the largest queued encode, its result and retained reference. Under DOCKER_BASE_PATH/tdarr prepare server, configs, logs and cache for the same user.
- Validate with `docker compose --env-file .env.example -f docker-compose.yml config --quiet`. After approval, sync docker/tdarr/docker-compose.yml from main via Arcane. Restrict initial access to the operator, register the first admin immediately and verify signed-out access is blocked. Check the UI over LAN and Tailscale, internal node connection and GPU access. Monitor the HTTPS UI in Kuma and resource use in Beszel.

## Phase 1: G3-only Quick Sync pilot

The [Phase 1 flow](flows/phase1-g3-qsv.json) is a native Tdarr flow export using official Community plugins (not a custom plugin or an installation script). Import it manually; Arcane manages Compose but does not apply Tdarr database/UI settings. Keep the standard community plugin repository enabled. Do not import or enable another transcode flow for the pilot.

### Before deployment

- With the media disk mounted and verified, create `tdarr-pilot` under the configured MEDIA_PATH, owned and writable by the configured PUID/PGID. The existing `scripts/setup-storage.sh` directory list includes it for future provisioning. On an already provisioned host, create just this directory; do not rerun disk provisioning merely to create it. The bind mount deliberately refuses to create a missing host directory; prepare it before merging/syncing.
- The pilot folder is outside all existing Jellyfin and *arr library roots. Copy a small number of representative files into it, not hardlinks, symlinks, moves or the only copy. Retain the originals outside the pilot and verify free space on both the media disk and Tdarr cache drive.
- Verify the internal node has `/dev/dri/renderD128` access and the configured render group. Check the existing Jellyfin playback baseline and resource use; do not assume Jellyfin hardware acceleration is enabled.
- Before starting workers, disable processing on any existing production Tdarr libraries. Do not point the pilot at download, movie or TV roots.

### Native Tdarr configuration

1. Import `flows/phase1-g3-qsv.json` (Flows tab, import flow JSON). Confirm all nodes resolve to installed Community plugins and versions and that all edges are connected as documented below. Export the configured flow after testing and use a reviewed Git change for future adjustments.
2. Add a library named Phase 1 Pilot with source `/data/pilot` and transcode cache `/temp`. Select the imported flow as its transcode flow (not a classic plugin stack). Leave folder watch and scan on start disabled for the pilot; scan manually after copying samples. Disable the library's separate health check queue; the flow includes a candidate health check.
3. On the Tdarr tab, turn **Auto accept successful transcodes OFF**. This is essential: enabling it bypasses the Require Review plugin. Keep it off for Phase 1.
4. In the node options for `tdarr-local`, turn **Allow GPU workers to do CPU tasks OFF**. Set one GPU transcode worker and zero CPU transcode workers; zero separate health-check workers. Initially leave workers stopped until the pilot is configured. Set the pilot library schedule to off-hours (suggest midnight–6 AM, America/Chicago), then enable Process Library and the transcode queue for the pilot only. Workers already running may finish after the schedule closes; pause/cancel if necessary.
5. For the first job, inspect the generated FFmpeg arguments: `hevc_qsv`, Main 10/p010le, quality 20, preset slow, mapped streams copied except video, no scaling/frame-rate change, and explicit metadata/chapter mapping. Reject any software encoder fallback. Phase 1 intentionally uses software **decoding** for legacy codec compatibility; encoding is QSV and candidate health checks request QSV. CPU load is still possible.
6. Watch Beszel for CPU, memory, temperature and free space, and check Jellyfin playback. Run one job at a time. If there is buffering, sustained high load, GPU errors or cache pressure, stop intake and cancel the active job if it needs to stop immediately; merely reducing workers to zero lets active jobs finish.

### Decision rules

| Step | Pilot policy |
| --- | --- |
| Source eligibility | MKV, exactly one video stream, H.264/VC-1/MPEG-2, explicit BT.709 transfer, 8-bit 4:2:0, progressive, 720p/1080p |
| Exclusions | Hardlinks, HDR, Dolby Vision, unknown transfer/field order, already-HEVC/AV1, other resolutions/containers |
| Savings opportunity | 1–25 GB source, at least 12 Mbps for 1080p or 6 Mbps for 720p (video bitrate where available; otherwise overall bitrate) |
| Encoding | Intel HEVC QSV Main 10, slow preset, quality 20 (starting value, not a measured quality score); preserve dimensions, frame rate, other streams, chapters and metadata |
| Candidate gates | Changed file, HEVC Main 10, same reported total number of streams, duration 99.5–100.5% of original, final size 40–85% of original, thorough native health check |
| Replacement | Require Review, then Replace Original File; rejected candidates fail the flow, and skipped sources never reach replacement |

The upper size ratio requires at least 15% actual file-size savings, and the lower bound rejects unusually large reductions during the pilot. The source bitrate, size range and quality settings are deliberately conservative pilot defaults, not universal encoding standards. A high-bitrate VC-1 Blu-ray could qualify if its FFprobe properties match the source checks. Missing source properties skip encoding rather than assuming SDR/progressive. FFmpeg errors fail the encode, but the native health check is not a strict all-stream decoder and may use CPU; native ratio and stream-count checks are not proof of track or metadata parity. There is no VMAF search, final VMAF gate or promise of perceptual transparency in Phase 1.

### Review and expansion

- Before clicking Reviewed, compare source and candidate: duration, resolution, frame rate, aspect ratio, color, every audio/subtitle/attachment stream and language/disposition, chapters, metadata, and actual bytes. Inspect the health-check log for errors even if Tdarr reports success. Watch representative dark, grainy, animated and high-motion scenes at normal viewing distance. Do not accept missing or questionable results; reject/cancel instead, leaving the reference intact.
- Validate at least one eligible encode, one already-efficient skip, one HDR/unknown-source skip, one hardlink skip (use disposable pilot files only), and a size/quality rejection. Confirm the original remains unchanged on all reject/skip paths, and the reviewed path replaces only the pilot copy. Test several copies before expanding.
- Test accepted pilot outputs on Jellyfin using a temporary test copy accessible to Jellyfin without overwriting an original. Verify Direct Play or Direct Stream status and audio/subtitles/seek on the onn 4K, Samsung/Yamaha setup and iPhone. Direct Play depends on client capabilities, selected tracks and container, not merely HEVC. Remove temporary test copies after review.
- Only after the pilot is accepted, explicitly approve applying the same flow to `/data/movies` and `/data/tvshows` with `/temp` cache, off-hours schedule, and manual review retained. Start with a small batch, keep recoverable originals and do not process active download directories. Hard-linked library files are skipped, avoiding broken seeds and wasted storage savings.
- Phase 2 is documented in [Windows gaming PC and adaptive quality pilot](remote-node.md). Keep auto accept off; validate the remote pipeline before changing production library settings. No paid feature is required for mapped nodes.

## Recovery and monitoring

Stop workers and quiesce Tdarr for encrypted Zerobyte backups of server and configs. Exclude cache and logs. Verify configuration restore procedures and maintain recoverable originals for important media before lossy conversion. Replacing source files is destructive; the writable mounts allow normal in-place library optimization. Git and configuration backups cannot recover original media. Roll back the application via Arcane stop and reviewed Git revert.

For Homarr, start with the HTTPS shortcut. Verify authenticated API compatibility before adding a transcoding widget. Report optimization separately from Jellyfin availability.

[Docker guide](https://docs.tdarr.io/docs/installation/docker/run-compose/) · [Authentication](https://docs.tdarr.io/docs/other/authentication/)
