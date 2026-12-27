# RomM Syncthing Bridge

Production-only integration of [RomM-Syncthing-Sync v3.0.0](https://github.com/amn-96/romm_syncthing_sync/tree/v3.0.0)
with RomM 5.5.2 and the existing Syncthing shares. The bridge is a separate service, not a second Syncthing
instance. The image, persistent state, routing and restart policy are unchanged.

## Storage and synchronization

The bridge and Syncthing use the same physical files on the G3 SSD. The bridge uses image-specific paths:

| Folder ID | PROD host | Syncthing path (both hosts) | Bridge path (PROD only) | OPS host |
| --- | --- | --- | --- | --- |
| `ra-saves` | `/mnt/media/sync/retroarch/saves` | `/var/syncthing/sync/retroarch/saves` | `/syncdata/saves` | `/srv/sync/retroarch/saves` |
| `ra-states` | `/mnt/media/sync/retroarch/states` | `/var/syncthing/sync/retroarch/states` | `/syncdata/states` | `/srv/sync/retroarch/states` |

Both bridge binds derive from `MEDIA_PATH`, use `create_host_path: false` and are writable. Syncthing's own
mount is unchanged and writable. The existing two shares are Send & Receive on PROD and Receive Only on OPS,
with Simple File Versioning (five versions) on OPS. These are runtime settings, not managed by this stack;
verify them rather than recreating the folders. No changes to device identities, backup jobs or versioning.

```text
Handhelds <--> PROD Syncthing --> OPS Syncthing (versioned)
                       |
                       ↕ (same files, read/write)
                  RomM bridge <--> RomM
```

The bridge starts in watch mode with `FULL_INITIAL_SYNC=true`, `PUSH_ONLY=false` and `FORCE_PUSH_SYNC=false`.
Both shared directories must be writable by the bridge; a read-only mount forces push-only in v3.0.0.
Local changes can be pushed to RomM and RomM changes pulled to PROD, then replicated by Syncthing to
handhelds and OPS. The full initial sync performs a pull pass followed by a push pass, so complete the
preflight before merging. The bridge watches local changes and polls RomM (default 30 minutes).
Its history/database and backups remain writable under `${DOCKER_BASE_PATH}/romm-sync-bridge`.
The upstream image's HTTP health check is retained; health is not evidence of a working save transfer.

On a future storage migration, stop the affected services, copy and verify the complete storage tree
(including Syncthing markers/history), update `MEDIA_PATH` on each affected Arcane environment, then recreate
the containers after verifying the new disk is mounted. Internal paths, folder IDs and persistent config
must stay the same. Do not migrate or delete the old `sync/saves` and `sync/states` automatically.

## Layout and matching

```text
sync/
  retroarch/
    saves/
      gba/mGBA/Game.srm
      gbc/Gambatte/Another Game.srm
      snes/Snes9x/Example.srm
      nes/Flat Game.srm
    states/
      gba/mGBA/Game.state1
      gbc/Gambatte/Another Game.state
      snes/Snes9x/Example.state.auto
  standalone/    (future, not mounted by this bridge)
```

Configure each RetroArch client to use the shared saves and states roots, sort by content directory
(platform slug or alias), and optionally sort saves by core; sort states by core. Directory names are
created by the client as games are played, not pre-created on the servers. A flat platform save is supported
too, but has no core tag. Prefer a consistent layout and one core per game across clients.

- The pinned version reads `SAVE_SYNC_FOLDER` / `STATE_SYNC_FOLDER` as the container paths. It loads the mounted
  `/config/platform_mapping.yaml` only if `PLATFORM_MAP_FILE` is set. The existing mapping (upstream v2.5.1,
  MIT) is retained and activated; the specified platform names already match. No new core aliases are needed.
- v3.0.0 normalizes built-in core names such as mGBA, Gambatte and Snes9x to `mgba`, `gambatte`, `snes9x`.
  The platform folder resolves to a RomM slug and the game matches its case-sensitive filesystem name, not its
  display title. Unmatched games, ambiguous duplicate ROMs and unknown core folders are skipped and reported.
- Core-specific saves pair with the same filename and emulator tag on RomM; flat saves can pair with any
  emulator tag (preferring no tag). States pair by filename. The local scanner retains only the newest
  same-named save/state within a platform, even across core subfolders. The UI flags flat/core duplicates.
  Do not use duplicate flat/core copies or assume this is independent multi-emulator storage.
- The scanner skips Syncthing dot directories, metadata names (including `.stfolder`, `.stversions`,
  `.stignore`, `.syncthing.*`, `sync-conflict`, and names containing `~`) and ignored extensions such as
  `.tmp`, `.txt`, `.log`, `.bak`. State screenshots are recognized. It is not a strict save-extension
  allowlist: keep other files outside these roots and review unsupported files before syncing.
- No standalone emulator data is mounted. A future integration needs a separately validated layout,
  file formats and naming/namespace strategy; a platform alias is not proof of compatibility.
  RomM browser playback compatibility and cross-core savestate compatibility are not guaranteed.

See the pinned [configuration guide](https://github.com/amn-96/romm_syncthing_sync/blob/v3.0.0/CONFIGURATION_GUIDE.md),
[core mappings](https://github.com/amn-96/romm_syncthing_sync/blob/v3.0.0/src/cores.py) and
[sync strategy](https://github.com/amn-96/romm_syncthing_sync/blob/v3.0.0/docs/SYNC_STRATEGY.md).

### Conflicts and snapshots

v3.0.0 uses content hashes and stored baselines rather than assuming the newest timestamp wins
(except local duplicate selection). Without a baseline, differing copies require a decision. If only one
side changes relative to its baseline, the bridge propagates that change; if both change, it holds a conflict
for review. A normal pull can overwrite an unchanged local file without a backup and a normal push can
replace a RomM asset. Keep independently recoverable backups. Syncthing conflict copies are surfaced for
review, not imported as ordinary saves. Do not choose conflict-resolution or force-push actions during
initial verification. RomM-only files are pulled only when eligible: byte-identical echoes are skipped,
occupied differing paths are held for review, and core-tagged files need an existing matching core directory.
RomM web-player/client uploads may keep timestamped filenames, so a successful pull does not guarantee
that a RetroArch client can automatically load the resulting file.

`ROMM_SNAPSHOTS` remains unset: fresh installations default to per-file sync and installations with existing
snapshot channels retain snapshot mode. RomM 5.5 supports snapshots, but we do not migrate modes in this
change. Do not disable snapshots once used by this bridge; v3.0.0 rejects that configuration.
Per-file RomM uploads can replace the previous asset; the Pi's Syncthing versions and existing backup
architecture remain important. Preserve RomM assets, database and bridge history together when backing up.

## Arcane configuration (after approval only)

Re-use the existing PROD Git Sync project for `docker/romm-sync-bridge`. Do not add this project to OPS.
Existing Arcane variables stay the same:

| Variable | PROD value |
| --- | --- |
| `MEDIA_PATH` | `/mnt/media` (OPS uses `/srv`, for Syncthing only) |
| `DOCKER_BASE_PATH` | `/docker` |
| `TZ` | `America/Chicago` |
| `TRAEFIK_BASE_DOMAIN` | existing PROD base domain |
| `ROMM_URL` | `http://romm:8080` |
| `SYNCTHING_URL` | `http://syncthing:8384` |
| `ROMM_API_TOKEN` | existing secret, never in Git |
| `SYNCTHING_API_KEY` | existing secret, never in Git |

All three services join external `proxynet`; Docker service names and internal ports avoid host loopback
bindings and Traefik for API traffic. The RomM token uses Bearer authentication with the intended RomM user.
Upstream documents the scopes `me.read`, `roms.read`, `assets.read`, `assets.write`,
`devices.read`, `devices.write`. Check them in RomM before deployment. No new Arcane variable is needed;
the internal mapping path and bidirectional mode are fixed in Compose.

The pinned [Syncthing Share Wizard](https://github.com/amn-96/romm_syncthing_sync/blob/v3.0.0/docs/SYNCTHING_SETUP.md)
can use the existing central Syncthing URL/key. Ordinary sync uses read-only API requests for device
attribution; the wizard's Apply can create/reuse shares, alter sharing relationships or accept shares
on a device with its own credentials. The Syncthing key is not a read-only credential. Do not use Apply,
onboarding fill, or change the existing folder IDs/shares for this integration. Because the mounts are writable,
the wizard could also create folders/anchors. Continue to manage shares in Syncthing manually. There is no need to supply OPS credentials to the bridge.

The bridge UI stays routed through Traefik (PROD: `https://romm-sync.picaro-house.duckdns.org`) and
loopback port 8082. Its existing Compose has no explicit upstream web UI auth variables; verify access
is restricted to trusted networks/administrators before deployment. Do not expose its management UI/API
publicly or forward its port; it can change shares, local files and RomM assets.
Never print real environment variables, API keys, raw API responses or full container inspection output.

### Preflight before approved merge/deploy

Arcane may automatically deploy main after a merge. Complete the following first:

1. Confirm the SSD is mounted and both new directories already exist. Confirm old roots are not abandoned
   data; if populated, review separately and do not copy/merge them blindly. The existing storage setup
   script now prepares only these new root directories in addition to the old ones for future provisioning;
   do not rerun it on production just for this integration.
   ```bash
   findmnt --mountpoint /mnt/media
   ls -ld /mnt/media/sync/retroarch/{saves,states}
   for c in syncthing romm-sync; do
     docker inspect "$c" --format '{{range .Mounts}}{{println .Source "->" .Destination "rw=" .RW}}{{end}}'
   done
   ```
2. From each Syncthing UI, confirm both IDs, paths, device membership, folder types, Up to Date status and
   OPS Simple File Versioning (five). Do not reset the database or re-add folders. Confirm the bridge can
   read and write the PROD directories without broadening permissions; inspect for conflicting duplicates,
   unsupported files and filename mismatches before permitting a full initial scan.
3. Verify an independently recoverable backup of RomM assets/database, the bridge's persistent data/history,
   and the saves/states. A previous version on OPS is not a complete RomM backup. If existing RomM assets
   overlap local files, review the bridge's history, conflicts and RomM-only assets before allowing initial sync.
   Normal local pulls are not covered by every Syncthing versioning policy; verify backup/restore readiness.
4. Validate the live API settings without printing credentials, using the read-only probe below on the
   existing bridge. Confirm the intended user/token scopes in RomM and UI access restrictions.
   Review CI; then approve merge and sync/redeploy **only** the existing PROD bridge via Arcane.

### API probe and post-deployment smoke test

Run on PROD, before and after deploying. This uses the configured credentials in the container
without displaying them, makes GET requests only, and checks the folder IDs and paths:

```bash
docker exec -i romm-sync python - <<'PY'
import os
import sys
import requests

def get(label, base_var, path, headers):
    try:
        response = requests.get(os.environ[base_var].rstrip("/") + path,
                                headers=headers, timeout=15, allow_redirects=False)
        print(f"{label}: HTTP {response.status_code}")
        if response.status_code != 200:
            sys.exit(1)
        return response.json()
    except (requests.RequestException, ValueError, KeyError) as exc:
        print(f"{label}: {type(exc).__name__}")
        sys.exit(1)

try:
    romm = {"Authorization": "Bearer " + os.environ["ROMM_API_TOKEN"]}
    syncthing = {"X-API-Key": os.environ["SYNCTHING_API_KEY"]}
except KeyError:
    sys.exit("Required credentials are not configured")
get("RomM heartbeat", "ROMM_URL", "/api/heartbeat", romm)
get("RomM authenticated user", "ROMM_URL", "/api/users/me", romm)
get("RomM platforms", "ROMM_URL", "/api/platforms", romm)
folders = get("Syncthing folders", "SYNCTHING_URL", "/rest/config/folders", syncthing)
expected = {"ra-saves": "/var/syncthing/sync/retroarch/saves",
            "ra-states": "/var/syncthing/sync/retroarch/states"}
actual = {f["id"]: f["path"].rstrip("/") for f in folders if f["id"] in expected}
if actual != expected:
    sys.exit("Syncthing folder IDs or paths do not match; stop and review")
print("Expected Syncthing folder IDs and paths verified")
PY
```

1. Confirm `docker ps --filter name=romm-sync` reports running/healthy and its two mounts are the new
   paths with `rw=true` (use the preflight inspect command). Confirm the bridge UI reports two-way mode.
   Confirm all three containers are attached to `proxynet` and the bridge UI opens. Check sync status, conflicts and logs locally; do not publish raw logs.
2. Select an owned game already indexed in RomM with a single matching filesystem name, a supported core,
   and no existing save/state on any device or in RomM for the test. From one RetroArch device, make a
   disposable in-game save and a separate save state, with the same ROM basename as RomM. Exit the game
   to flush writes. Do not reuse any real progress or test with fake text files.
3. Wait until the existing PROD and OPS shares are Up to Date. Confirm the two files are under the correct
   platform/core directories on both hosts, and compare their SHA-256 hashes with `sha256sum` locally.
   Wait for the bridge watcher (or initiate an ordinary full sync in its UI, not a forced push).
4. In RomM and the bridge UI, verify the correct game, platform, expected core tag (none for flat saves),
   and the save and state content. Download the disposable assets to a separate local test directory to
   compare hashes; do not overwrite device files. For an existing snapshot installation, inspect the
   corresponding channel/snapshot instead. Check there are no unexpected conflicts, unmatched games,
   duplicate imports, changes to shares or unexpected uploads. Repeat with a different disposable progress
   point if testing OPS version history; check the earlier version exists in OPS, without restoring it.
5. Test the reverse direction separately: choose a second disposable, already-indexed game with no
   existing saves/states and a compatible RomM web-player core whose folder already exists on PROD.
   Make a new save/state in RomM; exit the player to flush the writes. Wait for the RomM poll (default
   30 minutes), or initiate an ordinary full sync. Confirm the eligible RomM-only assets are pulled
   into the intended PROD platform/core directory, then replicated to OPS and the intended handheld.
   Compare the actual downloaded bytes/hashes with the RomM asset. A timestamped file may not be
   automatically usable in RetroArch; do not rename over any existing progress. If the bridge reports
   a missing core folder or conflict, stop and review rather than force a transfer. For snapshot-mode
   installations verify the channel behavior separately before relying on reverse sync of snapshots.
6. Stop the bridge and investigate if any unexpected transfer or conflict occurs. Leave test files in place
   until review; local deletion is not a promise of deleting the RomM asset. Confirm ordinary
   G3-to-Pi replication continues regardless of bridge status.

### Safety fallback and rollback

If two-way transfers cannot be validated safely, stop the bridge and use a separately reviewed PR to set
`PUSH_ONLY` to `"true"` and set `read_only: true` on both data binds. Keep `FORCE_PUSH_SYNC=false`.
This prevents bridge writes to the Syncthing directories while retaining uploads to RomM. No requirement
to change Syncthing share types or enable writes on OPS.

Rollback: stop only the PROD bridge via Arcane; leave both Syncthing instances and RomM running.
Review/revert the PR via a new PR and Arcane Git Sync. The prior Compose used writable legacy roots and
two-way mode, so **do not restart that configuration blindly**: verify those directories and the persistent
history, and use a reviewed safe upload-only rollback if needed. Preserve the new and legacy directories,
the bridge database and RomM assets; rolling back Compose does not undo any completed RomM uploads.
Restore affected assets from a verified backup only with explicit approval. Recheck both Syncthing
shares and replication. No volume deletion, resets or backup architecture changes.

## Static validation

From this project folder, use only the placeholder example when validating for CI:

```bash
docker compose --env-file .env.example -f docker-compose.yml config --quiet
```

Production mounts, actual secret scopes, transfer, snapshot state, UI access and conflict resolution
require live verification; a successful Compose check alone does not prove those.
