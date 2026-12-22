# ISC Kea DHCPv4

Kea assigns IPv4 addresses and distributes the gateway and AdGuard DNS via
DHCP options 3 and 6. AdGuard still handles DNS; the AT&T gateway still handles
routing, firewall and Wi-Fi. This project introduces no GUI, Control Agent,
proxy, extra database or custom automation. Edit Kea's native JSON configuration
manually. There is no web URL in development or production.

This is a **preparation-only** project. Do not create the production Arcane
Git Sync, start a DHCP server, change router DHCP or change the LAN until the
PR and the separate cutover have been approved. Never run Kea
and the gateway's DHCP server simultaneously on the same broadcast domain.

## Image and networking

Use the full community [jonasal/kea-dhcp4](https://github.com/JonasAlfredsson/docker-kea)
3.2.1 Alpine image, not the slim image or a custom build. The pinned
[Docker Hub index](https://hub.docker.com/r/jonasal/kea-dhcp4/tags)
includes linux/amd64 for G3 and linux/arm64 for Ops, so both use the same
Compose file and Kea version without emulation or native installations.
The maintainer's full image includes the HA and lease-command hooks.
The image entrypoint invokes Kea; pass only Kea arguments, not another
executable. The config directory is mounted read-only at /kea/config;
persistent lease and log directories mount at /kea/leases and /kea/logs.
The image is community-maintained, not an official ISC image. Review the
current image scan and validate both architectures before deployment.

DHCPv4 broadcasts must reach the actual LAN interface, so Linux host
networking and native raw DHCP sockets are intentional. This bypasses the
Docker bridge and port publishing; no proxynet or Traefik route is needed.
Kea listens on the explicitly selected LAN interface only. Keep the
default container capabilities required for raw sockets and UDP 67; no
privileged mode, Docker socket or extra capabilities are requested.
Use Linux for runtime tests; Docker Desktop/WSL may not expose the
physical LAN for broadcast delivery.

Use a trusted LAN. Do not forward UDP 67 or any future HA port on the
gateway. Verify host firewall/segmentation policy and restrict DHCP to the
LAN (raw DHCP sockets can bypass ordinary IP-layer filtering). Do not bind
to Tailscale, Wi-Fi if unused, Docker bridges, or wildcard interfaces.
This service neither supplies DHCPv6 nor changes IPv6 router advertisements.

## Inputs

| Compose variable | Description |
| --- | --- |
| DOCKER_BASE_PATH | Shared persistent root; Kea data uses kea/leases and kea/logs. |
| KEA_CONFIG_DIR | Absolute private host directory containing the manually prepared dhcp4.json. |
| TZ | America/Chicago. |

Set the equivalent variables in Arcane only after approval. The proposed
private path is /docker/kea/config on each host (KEA_CONFIG_DIR); use the
actual persistent root on each host. Arcane must resolve
the bind paths on the target Docker host. The example env deliberately
points at a nonexistent configuration directory; no bind is allowed
to create its source automatically. Do not store production config, lease
files, keys or a real .env in Git. Compose does not substitute variables
inside Kea's JSON. Instead, host-specific LAN addresses, pools, interfaces
and peer URLs are edited directly in the private native configuration file.
No configuration generator is necessary.

## Phase 1: standalone configuration (isolated testing only)

The checked-in config/kea-dhcp4.conf is a **reviewable example**, not a
live configuration. Use it as the basis of both peers' private dhcp4.json
files. Validate standalone only on an isolated network; the planned home
LAN cutover requires the hot-standby pair. Review and adjust it locally:

| Native configuration field | Proposed starting value |
| --- | --- |
| interfaces-config.interfaces | G3 enp3s0; Ops wlan0 until Ethernet (verify actual interfaces) |
| subnet4[0].subnet | 192.168.1.0/24 |
| subnet4[0].id | 1 (keep stable across peers) |
| routers | 192.168.1.254 |
| domain-name-servers | 192.168.1.187 for isolated primary tests; both DNS IPs for HA |
| pools | 192.168.1.20–192.168.1.59 (illustrative; not yet approved) |
| reservations | Empty; populate from a private inventory |
| valid-lifetime / renew-timer / rebind-timer | 3600 / 900 / 1800 seconds |

The sample 40-address pool deliberately avoids the existing gateway
dynamic pool (.64–.253) and known G3, Ops and gateway IPs. It is **not a claim
that these addresses are free or sufficient**. Inventory all live leases,
reservations and manually assigned addresses (including Ops).
Check capacity, select unused contiguous ranges, and split pools to exclude
every static/reserved address. Keep the initial pool disjoint from
outstanding gateway leases; expand into the old pool only after verifying
its leases have expired or been reconciled. Add known client reservations
with their actual MAC or client identifier and IP; the sample uses
reservations-out-of-pool, so keep reservations outside the dynamic ranges.
The actual client inventory is private. Keep authoritative=false during
the transition; review it after old leases have been reconciled.

The G3's currently reserved DHCP address alone is insufficient once AT&T
DHCP is disabled. Establish and test persistent host-side static IPv4,
prefix, gateway and independently working host DNS on G3 and Ops. Preserve
SSH/Tailscale access and the existing LAN addresses.
Do not change host configuration as part of this PR.

### Read-only preflight

On each proposed host, record the actual network state, existing DHCP
listeners and container inventory:

```bash
ip -br address
ip -4 route
sudo ss -lunp '( sport = :67 )'
docker ps --format 'table {{.Names}}\t{{.Status}}'
```

Also inventory the router's leases, reservations, DHCP settings, lease
expiry and IPv6 RA/RDNSS/DHCPv6 DNS. Verify AdGuard over TCP and UDP from
another LAN device, external DNS, friendly URL rewrites and the existing
remote access path. Confirm AdGuard's built-in DHCP is off.

### Validation without starting DHCP

In this project directory, use the complete non-secret examples for CI:

```bash
docker compose --env-file .env.example config --quiet
docker compose --env-file .env.example config --images
```

After approval, manually create the private config, lease and log directories
under the persistent host root with appropriately restricted permissions
(e.g. mode 0750). Copy the sample into the private directory as dhcp4.json,
and edit the native settings. Do not overwrite existing files or leases.
Ensure the image's effective user can read the config and write the lease
and log directories.
For native validation on the intended Linux host with the real interface
present, supply both the root and private service env files:

```bash
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env run --rm --no-deps \
  --entrypoint /bin/sh kea -ec '
    /usr/local/sbin/kea-dhcp4 -v
    test -r /usr/local/lib/kea/hooks/libdhcp_lease_cmds.so
    test -r /usr/local/lib/kea/hooks/libdhcp_ha.so
  '
docker compose --env-file ../../.env --env-file .env run --rm --no-deps \
  --entrypoint /usr/local/sbin/kea-dhcp4 kea -T /kea/config/dhcp4.json
```

The version/hook check and final native extended config check do not
start the DHCP server. Kea -T loads hooks and checks database configuration but does
not bind listening/control sockets. No live validation or startup is
authorized by the PR. The same check must pass for the combined HA
configuration on each target. A successful parse cannot establish
broadcast reception, addresses in use or fault tolerance.

## Controlled migration (separate approval required)

1. Inventory active leases and reservations; confirm a safe pool and
   independently persistent static IPs on both hosts. Record gateway
   settings, preserve local/IP-based access, and reserve a maintenance window.
2. Prepare both private HA configs (Phase 2 below). Verify config checks,
   firewall/TLS, broadcast reception, lease synchronization, failover and
   failback on an isolated test network before the household cutover.
3. With authorization, configure one Arcane project on each agent from
   the same main Compose path. Use host-scoped KEA_CONFIG_DIR and disable
   automatic deployment/redeployment until cutover approval. Never start
   a duplicate Compose instance.
4. Only after the preceding checks and cutover approval, disable AT&T
   DHCPv4, verify no competing responders, and start the coordinated pair.
   Keep the existing gateway as the default router. Confirm HA state.
5. Renew one test client's DHCP lease using its normal OS controls.
   Verify address, mask, gateway, both DNS addresses, external browsing,
   friendly URLs with VPN off, and remote access. Check the persisted
   leases and HA logs on both peers; verify IPv6 DNS behavior.
6. Test reserved clients and subsequent joins. Verify both peers'
   persistence, isolated failure and recovery. Renew more devices gradually;
   do not expand into outstanding gateway leases.

## Phase 2: G3 primary and Ops hot standby

The native config/ha-hooks.example.json contains the two fields to add to
the Dhcp4 object on **both** peers. It is a JSON fragment, not a separate
server config or an automatically loaded file. Use it only when both
machines are ready for isolated HA testing.

- G3 (homelab-prod) is the primary at 192.168.1.187, using enp3s0.
  Ops (homelab-ops) is the standby at 192.168.1.172, initially using wlan0.
  Verify both interfaces, host-side static IPv4, time synchronization and
  the shared image on each machine. Wi-Fi broadcast reception and recovery
  must pass live tests; Ethernet is preferred for final reliability.
  Verify libdhcp_lease_cmds.so and libdhcp_ha.so exist in the pinned image
  at /usr/local/lib/kea/hooks on each architecture before native -T checks.
- Copy the reviewed base config to both hosts privately. Adapt the interface
  on Ops, add the HA fragment on both and replace the documentation-only
  192.0.2.10 and 192.0.2.11 peer URLs with 192.168.1.187 and 192.168.1.172.
  Set this-server-name to primary on G3 and standby on Ops. Keep roles,
  subnet IDs, pools, reservations, and DNS options identical. After
  confirming both AdGuard instances, set domain-name-servers to
  "192.168.1.187, 192.168.1.172" on both peers. Clients can choose either DNS
  server at any time. The two DHCP containers must use separate lease data.
- Native HA uses hot-standby, a dedicated listener on each peer's
  TCP 8005 address, and lease updates / synchronization. No separate
  control agent or management HTTP endpoint is necessary. Before
  enabling the peer listeners, restrict inbound TCP 8005 on each server
  to the other server only, with no WAN or Tailscale port forwards.
  The fragment uses HTTP as a private, firewall-restricted lab example.
  For production use native mutual TLS (HTTPS peer URLs, trust-anchor,
  cert-file, key-file and require-client-certs=true in the HA relationship).
  Provision unique host certificates, trust anchors and keys privately
  under each host's mounted config directory and validate them; do not
  commit credentials or broaden listener access.
- Preserve independent persistent data on both nodes; do not share a live
  CSV over the network. Use fresh private lease directories for the first
  household deployment, reconciling existing gateway leases first. If
  converting an existing standalone Kea deployment later, preserve its
  primary lease database and back up config and leases before stopping it.
  Verify
  synchronization and both servers reach hot-standby before accepting
  normal traffic. Start with a fresh standby database and let Kea sync
  from the primary; investigate any conflicting lease data before joining.
- Test client acquisition and lease renewals, peer link loss versus a
  genuine primary outage, standby takeover, failback and lease
  synchronization on recovery. Check logs for HA state and lease errors.
  Failure detection uses heartbeats and unanswered client traffic; five
  unacknowledged clients and the documented delays are initial example
  values, not a guaranteed time bound. Tune and test on this small
  network. Do not manually force partner-down unless the other peer has
  been fenced. A network partition can otherwise lead to conflicts.
- Kea replicates leases, not the native config or AdGuard settings.
  DHCP redundancy alone does not provide DNS redundancy when the G3
  is offline. Keep the two configuration files aligned manually.

See the version-matched [HA documentation](https://kea.readthedocs.io/en/kea-3.2.1/arm/hooks.html#high-availability)
for the dedicated listener, TLS, state machine and synchronization.

## Rollback and backups

Disable any Arcane deployment/redeploy mechanism for this project before
stopping Kea; for HA stop both peers and verify no Kea DHCP responds on
the LAN. Restore prior AT&T DHCP settings, then renew one test client's
lease and check internet/DNS before restoring the rest. If the new pool
overlaps the old gateway pool, reconcile active leases before rollback
to prevent address conflicts. Keep the static server addresses stable
or restore the original host configuration in a controlled window.
The existing AdGuard, Traefik and Tailscale settings are unchanged.
For Git rollback use a reviewed revert and Arcane sync only after verifying
live DHCP ownership. Do not remove the persistent lease/config directories.

Back up the private config and lease directories, including CSV lease
rotation files, using an application-consistent snapshot or planned
stop. Preserve permissions and encrypt backups in the existing Zerobyte
to OneDrive workflow; arrange separate Pi backups. Do not commit
reservations, lease data, credentials or logs. Test restoration with the
same Kea version on an isolated network before relying on it.

## Verification scope

Static Compose and native config checks are preparation. They cannot
prove real DHCP broadcast handling, address availability, client renewal,
lease persistence after restart, HA failover or IPv6 DNS policy. Record
actual check outcomes in the pull request. Do not claim production
readiness until those live behaviors are separately verified.
