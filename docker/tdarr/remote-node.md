# Phase 2: Windows gaming PC and single-title adaptive quality test

The G3 remains the Tdarr server and Jellyfin host. The Windows node performs NVENC encoding and VMAF scoring when it is online. Radarr and Sonarr continue importing to their existing library paths. Tdarr processes **after import**, uses the shared cache for candidates, and replaces only an explicitly selected replaceable movie in its existing location during the test. Do not add a second Jellyfin library root or move titles between Arr root folders. Native Arr refresh does not change a title's assigned path.

Arcane does not configure Samba, Windows, Tdarr UI or Arr automatically. This is an operator-run test of exactly one replaceable movie in its production directory. Do not enable unattended whole-library processing or auto accept for any other file. See the README cache migration before syncing.

## 1. Home LAN connection

- The Compose publishes the Tdarr node API on the configured `HOST_LAN_IP:8266` for the Windows mapped node and preserves the existing `127.0.0.1:8266` binding for private local administration tunnels. Both bindings target the same container port. The web UI remains on container port 8265 behind the existing Traefik HTTPS router; neither its routing nor its current remote phone access changes.
- Set the existing shared `HOST_LAN_IP` value in Arcane to the G3's reserved LAN IPv4 (currently `192.168.1.187`). Do not add a new environment variable, change the root `.env.example`, or hardcode the address in Compose. The value must be assigned to the G3's LAN interface; Compose will fail to bind if it is not present.
- The Windows node connects to `http://192.168.1.187:8266` while on the home LAN. It does not require Tailscale, SSH tunneling, router forwarding, a Traefik TCP router or public exposure. When the gaming PC is off or away, jobs wait until it reconnects.
- Keep Tdarr authentication enabled and use a dedicated Tdarr node API key. The node API is reachable by devices on the trusted LAN, so enforce the existing LAN trust boundary: do not forward TCP 8266 on the router, do not expose it through Traefik, and do not permit untrusted guest/WAN networks to reach it. If the host firewall is enabled, allow TCP 8266 only from the gaming PC's reserved LAN address (currently `192.168.1.83`) and preserve existing rules; inspect the active firewall before changing it.
- Verify `docker port tdarr` shows both `127.0.0.1:8266` and `192.168.1.187:8266`. From the gaming PC, verify `Test-NetConnection 192.168.1.187 -Port 8266` and `Invoke-RestMethod http://192.168.1.187:8266/api/v2/status`. Also verify the existing phone UI still works at home and remotely through its current HTTPS/Tailscale path. Do not change the Traefik UI port or router configuration.

## 2. Host-native SMB (manual, after approval)

Reuse the existing host-native `Media` SMB share whose root is the configured MEDIA_PATH; it now contains movies, tvshows and tdarr-cache. Do not create a new service, additional share, or export the OS drive. Do not open SMB on the router, WAN or tailnet. Inspect the existing share, listeners and firewall; reserve the PC LAN address. Preserve approved existing clients. No Samba configuration changes are deployed by Git.

A legacy writable guest share is not an authenticated or read-only production boundary: anyone allowed on that LAN share can modify all exposed media. Guest authentication also cannot provide SMB signing/encryption. Prefer authenticated SMB3 on the existing share (reuse the dedicated non-login Samba account if appropriate), with access limited to approved LAN clients; do not weaken Windows signing/guest policies to make the connection work. If the existing share is guest-only, using it for this one test is an explicit risk acceptance, not a security safeguard. Stop if Windows refuses the connection; adopt authentication on the same share rather than disabling client protections. Restrict the LAN listener and TCP 445 to approved clients without breaking existing shares; do not enable a remote firewall blindly. Confirm the external disk is mounted and validate the actual effective access and encryption with `Get-SmbConnection` if authenticated. Never change ownership/permissions recursively.

Verify the configured Tdarr PUID/PGID and the Windows SMB identity can read the selected movie, create/read/rename/delete disposable files in the cache and write to the selected movie directory for replacement. Use targeted permissions as needed. Verify a non-approved client is denied or document the existing legacy share limitation before the test; the guest share must not be treated as suitable for unattended production rollout.

## 3. Windows node

Install the matching Tdarr Node version (currently server 3.01.00; check compatibility on upgrades), [ab-av1 v0.12.0](https://github.com/alexheretic/ab-av1/releases/tag/v0.12.0) Windows binary, and a version-pinned FFmpeg build including HEVC NVENC, libvmaf, libsvtav1 and libopus. Verify publisher/checksums where available. Add FFmpeg and ffprobe to the Windows node process PATH; ab-av1 uses PATH rather than Tdarr's bundled FFmpeg path. Set the native Tdarr node FFmpeg/ffprobe paths to the verified binaries. Check before configuring the flow:

```powershell
nvidia-smi
ffmpeg -version
ffmpeg -hide_banner -encoders | Select-String hevc_nvenc
ffmpeg -hide_banner -filters | Select-String libvmaf
ab-av1 --version
ab-av1 auto-encode --help
```

A listed encoder is not proof the GPU actually supports it: verify with a short encode of the selected source into the cache without overwriting it and inspect its output. Use the same Windows user/session to map shares and run Tdarr (mapped drives may be invisible to elevated or services running under a different identity). Map the existing Media share to one unused drive letter, for example `M:` via Windows Explorer or `net use M: \\G3_LAN_ADDRESS\Media` (prompt for credentials when applicable). This example assumes the share root equals MEDIA_PATH. No passwords or API keys in Git.

Create a separate Tdarr node API key through Tools → API Keys. Configure the Windows node with `serverURL` set to `http://127.0.0.1:8266` for the tunnel, `nodeName` set to a unique name, `nodeType` set to `mapped`, and the private `apiKey`. For an approved Tailscale Serve connection, use the G3's tailnet address/port instead. Example path translators:

```json
[
  {"server": "/temp", "node": "M:/tdarr-cache"},
  {"server": "/data/movies", "node": "M:/movies"},
  {"server": "/data/tvshows", "node": "M:/tvshows"}
]
```

The server and node cache must refer to the same underlying directory. Do not point a mapped node to a private Windows cache. Sample I/O and full-score passes can be network-intensive; start with one GPU worker, measure Ethernet/SMB throughput, local disk space and resource contention. Verify the job completes and staging is visible to both sides. Windows SMB hardlink reporting must be tested against Linux `stat` on disposable hardlinks before production; if unreliable, stop the rollout rather than dropping the guard.

## 4. Adaptive quality test in native Tdarr

Disable all existing libraries (including the obsolete `/data/pilot` library) and leave G3 transcode/health workers at zero; the local node stays installed for rollback. Leave Windows workers at zero during setup. Add a temporary library with source `/data/movies/<selected movie directory>` and cache `/temp`; do not scan the parent movie or TV root. Disable folder watch, scan on start and the separate health queue. Manually scan and verify the transcode queue has exactly the one intended video, no other pending jobs or staged items. Choose a replaceable, recoverable source that is not a hardlink/symlink and is not playing, downloading or seeding. If the source cannot be isolated to one file, stop. Assign a separate NVENC flow using the native plugins below, not the existing QSV flow. Do not import One Flow wholesale. Keep Auto accept successful transcodes **off** during setup.

Reuse the phase 1 source eligibility protections (hard links, SDR BT.709, one video stream, MKV, progressive legacy codecs, 720p/1080p, bitrate and size selection). Require `hevc_nvenc` on the worker. Use the official [Run CLI](https://docs.tdarr.io/docs/plugins/flow-plugins/index/tools/Run%20CLI/) plugin with Custom CLI Path pointing to the verified Windows ab-av1.exe. Enable output file creation and set output as working file. Output path and example arguments (paste into Tdarr, not a shell):

```text
Output file path: ${cacheDir}/${fileName}.mkv
CLI arguments: auto-encode -i "{{{args.inputFileObj._id}}}" -o "${outputFilePath}" -e hevc_nvenc --preset p6 --pix-format yuv420p10le --min-vmaf 95 --max-encoded-percent 85 --acodec copy --verify --fail-fast
```

Treat these as initial test settings, not a tested flow export. Validate hardware arguments and Main 10 output; FFmpeg may negotiate pixel format. Never pass `--overwrite-input`. ab-av1's search uses sample VMAF and predicted size; `--verify` checks decode/duration, not final VMAF. Use the native Compare File Size Ratio v2.0.0 gate: `greaterThan: 0`, `lessThan: 85`; output 1 continues, outputs 2 and 3 reject. Require changed file, expected HEVC Main 10, same stream count, duration 99.5–100.5% and thorough candidate health check (NVENC/CPU as supported and tested on the node). The actual output-size gate requires at least 15% savings, without an arbitrary 40% minimum. Reject implausible/truncated outputs based on duration, health, stream checks and review rather than size alone. Validate stream/chapters/metadata parity, especially subtitles and attachments (ab-av1 can drop unsupported data streams). Do not proceed on missing streams, a file access failure or unexpected encoder/container changes.

Add a second Run CLI node before Require Review, with no output-file creation or working-file change:

```text
vmaf --reference "{{{args.originalLibraryFile._id}}}" --distorted "{{{args.inputFileObj._id}}}"
```

The full VMAF command prints a score but does not fail for a low score. Run CLI v1.0.0 forwards only the process exit status (and does not export stdout as a flow variable). This is **not an automated VMAF >= 95 gate**. Keep Require Review then Replace Original File as the final nodes. Enable full CLI logging and verify the final score is available in the job report; reject below 95 or if missing/unparseable during manual review. No moves across library roots. Before widening the workflow, verify stream/chapters/metadata parity and representative dark, grainy, animated and motion-heavy content. No new custom script or plugin is introduced.

### Explicit single-title auto-accept test

1. Keep all other libraries and workers disabled and verify exactly one intended video is queued (no staged jobs). Confirm adequate cache headroom and recovery of the exact original, independently of Tdarr cache; record source properties/size and retain an independent reference if needed for post-replacement checks. Do not duplicate the production library or add a staging library root.
2. Prefer an initial run with auto accept OFF to validate the real input, candidate, full VMAF >= 95, size and stream parity; cancel/reject the staged candidate without replacing the original, confirm staging is empty, and requeue only that movie for the replacement test. A subsequent encode may differ. If skipping this preflight, explicitly accept the risk for this one replaceable title only.
3. Only after the operator accepts the risk, turn Auto accept successful transcodes ON and start exactly one Windows GPU transcode worker, zero CPU and health workers. This global switch bypasses Require Review, so the final score is logged but **cannot prevent a low score from being replaced**. Other hard gates must still reject failures; verify the guard wiring and full-score logging before enabling this exception. Never enable it with any other jobs queued/staged.
4. After the one job ends, stop the worker and disable the temporary library, immediately turn auto accept OFF, inspect the actual final VMAF and stream/chapters/metadata checks, verify playback and recover the original if score < 95, absent/unparseable, streams missing, or other quality checks fail. Treat that result as a failed test even if Tdarr reports success. This is a destructive single-file test, not permission for auto-accept on the full library. If recovery is unavailable or missing a required safeguard, do not start.

After the single-title test, and before expanding, obtain separate approval, ensure hardlink handling/seeding and Arr monitoring are safe, and add native Notify Radarr or Sonarr after replacement, followed by optional native naming policy and a second refresh. The Windows node must reach Arr via the approved private HTTPS routes (not Docker service DNS); store API keys in private Tdarr UI settings only. Confirm the file is known, the refresh completed and the expected record/path remains correct. Never automatically unmonitor titles. Test Jellyfin Direct Play/Direct Stream on actual devices, skip active playback and do not enable unattended replacement until the final VMAF threshold is actually enforced.

## 5. Acceptance and rollback

- Only the approved PC can reach the private node connection; verify SMB access boundaries (the legacy guest share is an explicit test-only limitation until secured). Verify the ordinary Traefik UI and local node still operate.
- Use the selected real movie for the test, not a copied pilot library. Check output, stream parity, full VMAF >= 95, actual savings >= 15%, no original change on hard-gate rejects, hardlink/HDR skip cases, and Jellyfin playback. Verify auto accept is OFF afterward.
- Stop the Windows node mid-job on a disposable copy, then verify source integrity and safe retry/requeue after reconnecting. Do not enable watch/auto-accept for the full production library while these are unverified.
- Pause workers before maintenance; stop the Windows node and tunnel for rollback, revoke its API key, revoke only dedicated Windows access if added (preserve the existing Media share), and undo the reviewed Compose change via Arcane if necessary. If using Serve, disable only the TCP 8266 listener, not all existing Serve settings. Restore the local test settings manually. Do not delete media or reinitialize Tdarr data.

References: [Tdarr mapped nodes](https://docs.tdarr.io/docs/nodes/nodes/), [path translators](https://docs.tdarr.io/docs/nodes/path-translators/), [authentication](https://docs.tdarr.io/docs/other/authentication/), [ab-av1](https://github.com/alexheretic/ab-av1/tree/v0.12.0), [Samba access controls](https://ubuntu.com/server/docs/how-to/samba/share-access-controls/), [Docker port publishing](https://docs.docker.com/engine/network/port-publishing/), [Tailscale Serve](https://tailscale.com/docs/reference/tailscale-cli/serve).
