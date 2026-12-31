# Phase 2: Windows gaming PC and adaptive quality pilot

The G3 remains the Tdarr server and Jellyfin host. The Windows node performs NVENC encoding and VMAF scoring when it is online. Radarr and Sonarr continue importing to their existing library paths. Tdarr processes **after import**, uses the shared cache for candidates, and replaces only an approved pilot copy in place. Do not add a second Jellyfin library root or move titles between Arr root folders. Native Arr refresh does not change a title's assigned path.

This PR prepares the connection and documents the pilot; Arcane does not configure Samba, Windows, Tdarr UI or Arr automatically. No production library processing or unattended replacement is authorized by this change.

## 1. Private connection

- Before syncing, pause Tdarr intake and let active workers finish; verify a recoverable configuration backup. Preserve the existing phase 1 flow and settings.
- The Compose change binds the node API to `127.0.0.1:8266` on the G3. No direct LAN/WAN publish, router forwarding, Traefik TCP router or new environment variable is needed. Keep authentication enabled. Verify Docker Engine is at least 28.0.0 (older releases have a loopback port exposure caveat), check `docker port tdarr`, and verify 8266 is not reachable directly from another LAN device.
- On Windows PowerShell, use the existing authorized SSH access to the G3. Leave this terminal running while the mapped node runs. Substitute the actual SSH login and G3 LAN or Tailscale address; do not disable host-key verification.

```powershell
ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -L 127.0.0.1:8266:127.0.0.1:8266 USER@G3_ADDRESS
```

From a second terminal, verify `Test-NetConnection 127.0.0.1 -Port 8266` and `Invoke-RestMethod http://127.0.0.1:8266/api/v2/status`. Stop the node before closing the tunnel. An optional persistent alternative is native Tailscale Serve TCP forwarding to the same loopback endpoint, **only after** verifying that tailnet policy restricts TCP 8266 to the gaming PC (no Funnel). Do not enable both connection methods unnecessarily.

## 2. Host-native SMB (manual, after approval)

Adopt an existing healthy Samba installation if present. Otherwise install Ubuntu's native `samba` package, not a new Compose service. Inspect current shares, listeners and firewall first. Reserve the Windows PC's LAN address; restrict TCP 445 inbound to that address on the G3 LAN interface, including before enabling a new Samba listener. Do not open SMB on the router, WAN, guest network or tailnet. Preserve any existing approved shares and firewall policy rather than replacing global config blindly.

Create a dedicated non-login Linux/Samba identity (for example `tdarr-smb`) and set its Samba password interactively with `sudo smbpasswd -a tdarr-smb`. Do not reuse the SSH or admin password. Grant only the filesystem permissions necessary for these shares via existing group permissions or targeted POSIX ACLs; the configured Tdarr PUID/PGID must also be able to read/write the pilot/cache output. Do not recursively chown media or make it world-writable. Verify the external disk is mounted before making shares available; ensure Samba is not serving underlying empty mountpoint directories if the disk is absent.

For a **new** Samba server, restrict the global listener to the actual LAN interface and loopback (`interfaces = lo LAN_INTERFACE`, `bind interfaces only = yes`, `smb ports = 445`, `server min protocol = SMB2_02`). Do not enable NetBIOS discovery or guest shares. Review existing global policy if Samba was already installed. Add the following share definitions to the local `/etc/samba/smb.conf` or an explicitly included local file, substituting actual configured paths and the PC's reserved IPv4 address. These are documentation placeholders, not Compose variables.

```ini
[tdarr-pilot]
    path = MEDIA_PATH/tdarr-pilot
    valid users = tdarr-smb
    hosts allow = PC_LAN_IP
    hosts deny = ALL
    guest ok = no
    browseable = no
    server smb encrypt = required
    follow symlinks = no
    read only = no

[tdarr-cache]
    path = DOCKER_BASE_PATH/tdarr/cache
    valid users = tdarr-smb
    hosts allow = PC_LAN_IP
    hosts deny = ALL
    guest ok = no
    browseable = no
    server smb encrypt = required
    follow symlinks = no
    read only = no

[tdarr-movies]
    path = MEDIA_PATH/movies
    valid users = tdarr-smb
    hosts allow = PC_LAN_IP
    hosts deny = ALL
    guest ok = no
    browseable = no
    server smb encrypt = required
    follow symlinks = no
    read only = yes

[tdarr-tv]
    path = MEDIA_PATH/tvshows
    valid users = tdarr-smb
    hosts allow = PC_LAN_IP
    hosts deny = ALL
    guest ok = no
    browseable = no
    server smb encrypt = required
    follow symlinks = no
    read only = yes
```

Only pilot and cache are writable initially. Do not expose the entire media or Docker directory, downloads, backups, server/configs or logs. Validate local configuration with `sudo testparm -s` before restarting/reloading smbd; verify access from the allowed PC and denial from another host. Confirm Windows negotiated SMB3 encryption using `Get-SmbConnection`. Validate a disposable create/read/rename/delete on both pilot and cache through Windows and confirm resulting ownership and permissions from the G3. Keep movies/TV read-only until a separate production approval.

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

A listed encoder is not proof the GPU actually supports it: verify with a short encode of a disposable pilot file and inspect its output. Use the same Windows user/session to map shares and run Tdarr (mapped drives may be invisible to elevated or services running under a different identity). Example drive letters P: pilot, R: cache, M: movies, T: TV; use any free letters, mapping to the corresponding G3 SMB shares with Windows Explorer or `net use` and prompted credentials. No passwords or API keys in Git.

Create a separate Tdarr node API key through Tools → API Keys. Configure the Windows node with `serverURL` set to `http://127.0.0.1:8266` for the tunnel, `nodeName` set to a unique name, `nodeType` set to `mapped`, and the private `apiKey`. For an approved Tailscale Serve connection, use the G3's tailnet address/port instead. Example path translators:

```json
[
  {"server": "/data/pilot", "node": "P:/"},
  {"server": "/temp", "node": "R:/"},
  {"server": "/data/movies", "node": "M:/"},
  {"server": "/data/tvshows", "node": "T:/"}
]
```

The server and node cache must refer to the same underlying directory. Do not point a mapped node to a private Windows cache. Sample I/O and full-score passes can be network-intensive; start with one GPU worker, measure Ethernet/SMB throughput, local disk space and resource contention. Verify the job completes and staging is visible to both sides. Windows SMB hardlink reporting must be tested against Linux `stat` on disposable hardlinks before production; if unreliable, stop the rollout rather than dropping the guard.

## 4. Adaptive quality pilot in native Tdarr

Disable production libraries and leave G3 transcode/health workers at zero; the local node stays installed for rollback. Set the Windows node to one GPU transcode worker and no CPU transcode workers. Keep Auto accept successful transcodes **off**. Use isolated copies under `/data/pilot`; manually scan and assign a separate flow, not the existing QSV flow. Do not import One Flow wholesale.

Reuse the phase 1 source eligibility protections (hard links, SDR BT.709, one video stream, MKV, progressive legacy codecs, 720p/1080p, bitrate and size selection). Require `hevc_nvenc` on the worker. Use the official [Run CLI](https://docs.tdarr.io/docs/plugins/flow-plugins/index/tools/Run%20CLI/) plugin with Custom CLI Path pointing to the verified Windows ab-av1.exe. Enable output file creation and set output as working file. Output path and example arguments (paste into Tdarr, not a shell):

```text
Output file path: ${cacheDir}/${fileName}.mkv
CLI arguments: auto-encode -i "{{{args.inputFileObj._id}}}" -o "${outputFilePath}" -e hevc_nvenc --preset p6 --pix-format yuv420p10le --min-vmaf 95 --max-encoded-percent 85 --acodec copy --verify --fail-fast
```

Treat these as initial pilot settings, not a tested flow export. Validate hardware arguments and Main 10 output; FFmpeg may negotiate pixel format. Never pass `--overwrite-input`. ab-av1's search uses sample VMAF and predicted size; `--verify` checks decode/duration, not final VMAF. The actual output-size gate must require at least 15% savings, without an arbitrary 40% minimum. Reject implausible/truncated outputs based on duration, health, stream checks and review rather than size alone. Validate stream/chapters/metadata parity, especially subtitles and attachments (ab-av1 can drop unsupported data streams). Do not proceed on missing streams, a file access failure or unexpected encoder/container changes.

Add a second Run CLI node before Require Review, with no output-file creation or working-file change:

```text
vmaf --reference "{{{args.originalLibraryFile._id}}}" --distorted "{{{args.inputFileObj._id}}}"
```

The full VMAF command prints a score but does not fail for a low score. It is **manual review only** until a tested fail-closed threshold mechanism is approved; do not imply that Run CLI's successful exit alone proves 95. Check the score in the job report; reject below 95 or if missing/unparseable, even when size/duration/health checks pass. Test representative dark, grainy, animated and motion-heavy titles and Jellyfin clients before approving anything. Keep recovery originals outside pilot. Finish with Require Review then Replace Original File on pilot copies only; no moves across library roots.

After separate production approval, enable write access for the selected media share, ensure hardlink handling/seeding and Arr monitoring are safe, and add native Notify Radarr or Sonarr after replacement, followed by optional native naming policy and a second refresh. The Windows node must reach Arr via the approved private HTTPS routes (not Docker service DNS); store API keys in private Tdarr UI settings only. Confirm the file is known, the refresh completed and the expected record/path remains correct. Never automatically unmonitor titles. Test Jellyfin Direct Play/Direct Stream on actual devices, skip active playback and do not enable unattended replacement until the final VMAF threshold is actually enforced.

## 5. Acceptance and rollback

- Only the gaming PC can reach the authorized connection; non-approved clients cannot access node port or SMB. Verify the ordinary Traefik UI and local node still operate.
- Run the pilot on copied media. Check output, stream parity, full VMAF >= 95, actual savings >= 15%, no original change on rejects, hardlink/HDR skip cases, and Jellyfin playback.
- Stop the Windows node mid-job on a disposable copy, then verify source integrity and safe retry/requeue after reconnecting. Do not enable watch/auto-accept on production while these are unverified.
- Pause workers before maintenance; stop the Windows node and tunnel for rollback, revoke its API key, remove only its Samba share definitions/access and undo the reviewed Compose change via Arcane if necessary. If using Serve, disable only the TCP 8266 listener, not all existing Serve settings. Restore the local pilot settings manually. Do not delete media or reinitialize Tdarr data.

References: [Tdarr mapped nodes](https://docs.tdarr.io/docs/nodes/nodes/), [path translators](https://docs.tdarr.io/docs/nodes/path-translators/), [authentication](https://docs.tdarr.io/docs/other/authentication/), [ab-av1](https://github.com/alexheretic/ab-av1/tree/v0.12.0), [Samba access controls](https://ubuntu.com/server/docs/how-to/samba/share-access-controls/), [Docker port publishing](https://docs.docker.com/engine/network/port-publishing/), [Tailscale Serve](https://tailscale.com/docs/reference/tailscale-cli/serve).
