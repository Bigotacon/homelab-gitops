# Tdarr on the G3

Tdarr optimizes existing movie and TV files to reclaim space on the media drive. Compose runs the server and its internal node using the G3 Intel GPU. Movie and TV mounts remain writable. Phase 1 is the optional local Quick Sync test/rollback; Phase 2 uses the Windows mapped node and the existing host-native Media SMB share. Test one replaceable title in its real library directory, not a separate pilot folder. No extra container or custom encoding plugin is needed. Configure the flow, libraries and workers through the native Tdarr UI after deployment.

## Setup

- Production https://tdarr.picaro-house.duckdns.org and development https://tdarr.dev-picaro-house.duckdns.org use https://tdarr.${TRAEFIK_BASE_DOMAIN} via Traefik on external proxynet. Only the UI on 8265 is routed; the UI is not bound directly to the host. The node API on 8266 retains its loopback binding and is additionally published on the configured G3 LAN address for the Windows mapped node. See [Phase 2 remote node setup](remote-node.md).
- Verify the Intel render device with `ls -l /dev/dri/renderD128` and set TDARR_RENDER_GID from `stat -c %g /dev/dri/renderD128`. This is a Linux Intel deployment. On Docker Desktop without that device, validate Compose only.
- Supply the example variables through Arcane using the correct host values. Verify MEDIA_PATH is mounted and movies and tvshows exist and are writable by PUID/PGID. Create `MEDIA_PATH/tdarr-cache` on the verified mounted media disk before Arcane sync. The cache is outside the movie/TV roots and is mounted as `/temp`. Under DOCKER_BASE_PATH/tdarr prepare server, configs and logs for the same user. See cache migration below.
- Validate with `docker compose --env-file .env.example -f docker-compose.yml config --quiet`. After approval, sync docker/tdarr/docker-compose.yml from main via Arcane. Restrict initial access to the operator, register the first admin immediately and verify signed-out access is blocked. Check the UI over LAN and Tailscale, internal node connection and GPU access. Monitor the HTTPS UI in Kuma and resource use in Beszel.

## Optional downloaded video library

The same `MEDIA_PATH/videos` directory used by MeTube and Jellyfin is
mounted at `/videos` (outside `/data` so existing movie/TV scans cannot
accidentally include it). Provision this directory on the verified media
disk before sync; see [MeTube setup](../metube/README.md). Do not create or
enable a Tdarr library for it initially. Test playback in Jellyfin first;
web videos are typically already compressed, so keep them as-is unless
there is a demonstrated compatibility or storage benefit.

If optimization is approved later, add a separate mapped Windows node path
translator: server `/videos`, node `\\\\192.168.1.187\\Media\\videos` (adjust for
the actual existing Media share). Verify access and use the existing
`/temp` cache. Create a separate library at `/videos` with a separate
tested flow; do not reuse the movie flow or enable unattended replacement.
Use manual review and a new-file hold, check MeTube completion, and test
one recoverable video before enabling watch. Do not scan audio or incomplete
download paths. Do not include this mount in the existing movie/TV flows.

## Cache migration (existing installation)

- Disable all libraries, folder watches and auto accept; stop intake, finish or safely cancel active jobs, clear or resolve staged candidates without replacing originals and back up the Tdarr configuration. Disable/remove the old `/data/pilot` library in Tdarr without deleting any media; the new Compose no longer mounts it.
- Verify the external media disk is mounted. Create only `tdarr-cache` under the configured MEDIA_PATH, owned/writable by PUID/PGID. The existing storage provisioning list includes it; do not rerun the storage setup merely to create this directory. The guarded bind refuses to create a missing directory. Keep the old internal cache and optional pilot files untouched until no jobs need them; do not copy old work directories to the new cache.
- After approved sync, confirm `/temp` resolves to the new external cache and the Windows mapped path points at the same directory. No library cache path change is required inside Tdarr. Use one worker, check free space before each title, and leave room for the candidate, sampling, any recovery reference and concurrent downloads; pause if space becomes tight. Never let a cache fill the media disk.
- For rollback, stop workers and resolve staging before reverting the Compose mount. The prior internal cache and pilot directory remain available if they existed; restore their paths/settings only after verifying the directories. Do not delete either cache as part of deployment.

## Phase 1: G3-only Quick Sync test

The [Phase 1 flow](flows/phase1-g3-qsv.json) is a native Tdarr flow export using official Community plugins (not a custom plugin or an installation script). Import it manually; Arcane manages Compose but does not apply Tdarr database/UI settings. Keep the standard community plugin repository enabled. Do not import or enable another transcode flow for the pilot.

### Before deployment

- Choose a single replaceable title in its existing movie directory. Do not select an entire movie/TV root. Verify the source is not a hardlink or symlink, not actively downloading/seeding or playing, and that an exact original can be recovered independently if needed. Do not use irreplaceable media. Verify free space on the external media/cache disk.
- Verify the internal node has `/dev/dri/renderD128` access and the configured render group. Check the existing Jellyfin playback baseline and resource use; do not assume Jellyfin hardware acceleration is enabled.
- Before starting workers, disable processing on all other Tdarr libraries. Do not point the test at download directories or the full movie/TV roots.

### Native Tdarr configuration

1. Import `flows/phase1-g3-qsv.json` (Flows tab, import flow JSON). Confirm all nodes resolve to installed Community plugins and versions and that all edges are connected as documented below. Export the configured flow after testing and use a reviewed Git change for future adjustments.
2. Add a temporary single-title library with source `/data/movies/<selected movie directory>` and transcode cache `/temp`. Verify the scan queues only the chosen file. Select the imported flow as its transcode flow (not a classic plugin stack). Leave folder watch and scan on start disabled for the pilot; scan manually after copying samples. Disable the library's separate health check queue; the flow includes a candidate health check.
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
| Candidate gates | Changed file, HEVC Main 10, same reported total number of streams, duration 99.5–100.5% of original, final size 0–85% of original, thorough native health check |
| Replacement | Require Review, then Replace Original File; rejected candidates fail the flow, and skipped sources never reach replacement |

The upper size ratio requires at least 15% actual file-size savings; setting the lower bound to 0 removes the arbitrary 40% minimum. This is not a quality score: zero-length, truncated or invalid candidates must still fail the changed-file, duration, stream and health checks. The source bitrate, size range and quality settings are deliberately conservative pilot defaults, not universal encoding standards. A high-bitrate VC-1 Blu-ray could qualify if its FFprobe properties match the source checks. Missing source properties skip encoding rather than assuming SDR/progressive. FFmpeg errors fail the encode, but the native health check is not a strict all-stream decoder and may use CPU; native ratio and stream-count checks are not proof of track or metadata parity. There is no VMAF search, final VMAF gate or promise of perceptual transparency in Phase 1.

### Review and expansion

- Before clicking Reviewed, compare source and candidate: duration, resolution, frame rate, aspect ratio, color, every audio/subtitle/attachment stream and language/disposition, chapters, metadata, and actual bytes. Inspect the health-check log for errors even if Tdarr reports success. Watch representative dark, grainy, animated and high-motion scenes at normal viewing distance. Do not accept missing or questionable results; reject/cancel instead, leaving the reference intact.
- Validate at least one eligible encode, one already-efficient skip, one HDR/unknown-source skip, one hardlink skip (use disposable pilot files only), and a size/quality rejection. Confirm the original remains unchanged on all reject/skip paths, and the reviewed path replaces only the selected file. Use recoverable titles for replacement tests.
- Test accepted outputs on Jellyfin in the existing movie directory. Verify Direct Play or Direct Stream status and audio/subtitles/seek on the onn 4K, Samsung/Yamaha setup and iPhone. Direct Play depends on client capabilities, selected tracks and container, not merely HEVC. Retain a recoverable original until review is complete.
- Only after the pilot is accepted, explicitly approve applying the same flow to `/data/movies` and `/data/tvshows` with `/temp` cache, off-hours schedule, and manual review retained. Start with a small batch, keep recoverable originals and do not process active download directories. Hard-linked library files are skipped, avoiding broken seeds and wasted storage savings.
- Phase 2 is documented in [Windows gaming PC and single-title auto-accept test](remote-node.md). Phase 1 remains manual review only; Phase 2 permits a narrowly scoped, operator-approved auto-accept test. Do not enable unattended whole-library replacement. No paid feature is required for mapped nodes.

## Recovery and monitoring

Stop workers and quiesce Tdarr for encrypted Zerobyte backups of server and configs. Exclude `MEDIA_PATH/tdarr-cache`, any legacy `DOCKER_BASE_PATH/tdarr/cache`, and logs from all backup jobs; Zerobyte does not mount the new cache. Verify configuration restore procedures and maintain recoverable originals for important media before lossy conversion. Replacing source files is destructive; the writable mounts allow normal in-place library optimization. Git and configuration backups cannot recover original media. Roll back the application via Arcane stop and reviewed Git revert.

For Homarr, start with the HTTPS shortcut. Verify authenticated API compatibility before adding a transcoding widget. Report optimization separately from Jellyfin availability.

[Docker guide](https://docs.tdarr.io/docs/installation/docker/run-compose/) · [Authentication](https://docs.tdarr.io/docs/other/authentication/)
