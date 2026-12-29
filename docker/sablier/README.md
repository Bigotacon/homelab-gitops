# Sablier

Standalone on-demand lifecycle service for the G3 and local Docker Desktop/WSL development.
No public URL or published port. Traefik calls `http://sablier:10000` on the
private control network. Develop at https://webtop.dev-picaro-house.duckdns.org
using the Webtop project, not a direct Sablier UI.

## Dependencies and approved rollout order

1. Upgrade/sync the existing Traefik project with Sync Files enabled. It owns
   the internal `sablier-control` network and loads the pinned v1.6.0 plugin.
   Traefik v3.8+ is required. Verify the plugin loads and existing HTTPS routes
   still work before continuing. The shared Traefik config also loads the plugin
   on the Pi, but no Sablier or Webtop project is required there.
2. Register `docker/sablier/docker-compose.yml` as a separate Arcane Git Sync
   on the same host, following main after approval, with Sync Files enabled
   (the HAProxy config must be included). Set TZ from the host environment.
3. Verify both HAProxy and Sablier are healthy; then enroll Webtop as its own Git Sync.
   Sablier waits for the proxy's Docker API ping to succeed before starting.
   Do not attach unrelated services or the Webtop container to the control/API networks.
   Do not create duplicate Compose projects.

    docker compose --env-file .env.example config --quiet

Sablier discovers containers with `sablier.enable=true` and a unique
`sablier.group`. A new opted-in app needs its own Traefik router
and Sablier middleware, not a new Sablier service. Do not enable pause or
resource-throttling modes without extending/reviewing the Docker ACL.

## Arcane file permissions

Arcane v3.3.1's Git Sync writes non-executable synced files using
`ARCANE_FILE_PERM` (this repository sets `0600`). Docker Compose v5.8.1,
used by this Arcane release, bind-mounts file-backed configs read-only and
preserves the source file's ownership and mode. Setting a Compose config
`mode` or `uid` does not correct the host file permissions. With all Linux
capabilities dropped, UID 0 in HAProxy cannot read a 0600 config owned by
Arcane's non-root user. The proxy exits and Sablier cannot connect.

Keep Arcane's restrictive file mode. Restore only the usual Docker
`DAC_OVERRIDE` capability to HAProxy so it can read the config. The root
filesystem and both mounts remain read-only; the Docker API HTTP ACL,
private network, no-new-privileges and all other dropped capabilities remain
unchanged. Sablier itself gains no privileges. No host chmod, new environment
variable or script is required, including after another Git Sync. This does
broaden discretionary file access for the proxy inside its container; the
read-only mounts and API allowlist are retained. Compose Check reproduces
0600 permissions, verifies the old configuration fails, starts both pinned
containers and tests the permitted ping and a denied API endpoint.

Source: [Arcane v3.3.1 sync writer](https://github.com/getarcaneapp/arcane/blob/v3.3.1/backend/pkg/projects/fs_writer.go),
[Compose v5.8.1 file-config mounts](https://github.com/docker/compose/blob/v5.8.1/pkg/compose/create.go).

## Security and lifecycle

The proxy uses the HAProxy 3.2 LTS Alpine patch release, pinned by version and
multi-architecture registry digest. The Sablier image is also digest-pinned.
Verify manifest availability when updating either image; Compose Check validates
the ACL and clean startup using the exact pinned images, not separate test versions.

Only the isolated HAProxy socket proxy mounts the Docker socket. Its read-only
mount is not a Docker API permission boundary; the default-deny HTTP ACL is.
The ACL permits version/ping, event stream, container list/inspect and
start/stop/wait (including versioned API paths). It denies create/delete,
exec, archive, image, network, volume, build and update operations. These
routes were checked against Sablier v1.22.2's Docker provider source.
The proxy can still inspect sensitive container metadata and start/stop
arbitrary existing containers if compromised: it cannot enforce Docker labels.
Sablier itself rejects unlabeled requests and rechecks the label on expiration.
Never publish either port or join untrusted containers to either control network.
Traefik's existing Docker access is unchanged.

Webtop and code-server use their native logins after wake. The Sablier
middleware does not authenticate requests, so any client able to reach the
application URL may start its container, even without app credentials.
Verify the wake URLs are reachable only from trusted LAN/VPN networks;
do not expose them publicly.

A restart of Sablier deliberately stops opted-in running workloads, including
an active Webtop desktop. No session-state database or backup is needed; session
timers are ephemeral. Saved application files are owned and backed up by each
application's project. External starts (including Arcane up after sync) are
stopped again by Sablier; a Git Sync can briefly start or recreate the desktop.
Schedule updates when no one is using it.

Monitor Sablier's Docker health or logs, not the application's wake URL.
Do not use Arcane Auto-Heal or Watchtower to restart opted-in stopped apps.
Keep Sablier itself normally running. For production recovery, revert approved
changes and sync; if taking the stack down, stop Webtop first, then Sablier,
then remove the Traefik network only when no consumer is attached.

## Image security review (2026-12-28)

Trivy v0.77.0 remote image scans identified residual HIGH findings in the
published pins. No CRITICAL findings were reported for these four images.
Updating Traefik to v3.8.3 reduced HIGH package findings from 19 to 3;
updating Webtop to alpine-xfce-16a5146e-ls9 reduced HIGH/CRITICAL findings
from 148/8 to 6/0. The new upstream default (Ubuntu) had 8/0; the explicit
Alpine XFCE flavor preserves the original desktop and had fewer findings. Counts are per package finding, not unique CVEs, and can change.

- HAProxy and Traefik: CVE-2026-124747 in BusyBox (FTP resume). HAProxy
  uses only the private HTTP-to-Unix-socket proxy route; no FTP is configured.
  The official Debian HAProxy variant had additional unresolved HIGH findings.
- Sablier: CVE-2026-97044 in Go x/net. v1.22.2 remains the latest stable
  release checked. Restrict API access to the control network.
- Webtop: residual TeX Live, Vim and setuptools findings. Keep the desktop private and
  require native app authentication after wake; verify trusted network access
  to wake URLs. Review the new image on disposable Docker before
  approving rollout, particularly desktop compatibility and persistent data.

These are mitigations, not patches. Follow Dependabot and upstream releases
for patched published images; do not waive findings or disable scans. Do not
assume a passing advisory Security Scan means zero vulnerabilities.

## Upstream references

- [Sablier v1.22.2](https://github.com/sablierapp/sablier/releases/tag/v1.22.2)
- [Docker provider source](https://github.com/sablierapp/sablier/tree/v1.22.2/pkg/provider/docker)
- [Traefik plugin v1.6.0](https://github.com/sablierapp/sablier-traefik-plugin/tree/v1.6.0)
- [Sablier CLI](https://sablierapp.dev/v1.22/reference/cli/)
- [HAProxy official image](https://hub.docker.com/_/haproxy)
