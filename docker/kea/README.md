# ISC Kea DHCPv4

Kea assigns IPv4 addresses and distributes the gateway and AdGuard DNS via
DHCP options 3 and 6. AdGuard still handles DNS; the AT&T gateway still handles
routing, firewall and Wi-Fi. This project introduces no GUI, Control Agent,
proxy, extra database or custom automation. Edit Kea's native JSON configuration
manually. There is no web URL in development or production.

This is a **preparation-only** project. Do not create the production Arcane
Git Sync, start a DHCP server, change router DHCP or change the LAN until the
PR and the separate cutover have been approved. Never run standalone Kea
and the gateway's DHCP server simultaneously on the same broadcast domain.

## Image and networking

The [official ISC Cloudsmith image](https://kb.isc.org/docs/isc-kea-packages)
is pinned to the [Kea 3.2.1 stable release](https://www.isc.org/kea/) and
its registry manifest digest. That manifest contains linux/amd64 and an
attestation entry, but no runnable arm64 image. This Compose project targets
the G3. Do not force amd64 emulation on the Pi for production DHCP. The
[ISC Kea 3.2 package repository](https://cloudsmith.io/~isc/repos/kea-3-2/packages/)
publishes native arm64 packages, including isc-kea-dhcp4 and isc-kea-hooks
for Debian. Confirm the Pi's actual OS, architecture and package version
before choosing a native package deployment, or a subsequently verified
official arm64 image. Both peers should run the same supported Kea version.
The HA configuration is independent of Docker.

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
| DOCKER_BASE_PATH | Shared persistent root; Kea lease data lives under kea/leases. |
| KEA_CONFIG_DIR | Absolute private host directory containing the manually prepared kea-dhcp4.conf. |
| TZ | America/Chicago. |

Set the equivalent variables in Arcane only after approval. It must resolve
the bind paths on the target Docker host. The example env deliberately
points at a nonexistent configuration directory; neither bind is allowed
to create its source automatically. Do not store production config, lease
files, keys or a real .env in Git. Compose does not substitute variables
inside Kea's JSON. Instead, host-specific LAN addresses, pools, interfaces
and peer URLs are edited directly in the private native configuration file.
No configuration generator is necessary.

## Phase 1: standalone G3 (preparation only)

The checked-in config/kea-dhcp4.conf is a **reviewable example**, not a
live configuration. Review and adjust it locally:

| Native configuration field | Proposed starting value |
| --- | --- |
| interfaces-config.interfaces | enp3s0 (verify Ethernet interface) |
| subnet4[0].subnet | 192.168.1.0/24 |
| subnet4[0].id | 1 (keep stable across peers) |
| routers | 192.168.1.254 |
| domain-name-servers | 192.168.1.187 (G3 AdGuard only initially) |
| pools | 192.168.1.20–192.168.1.59 (illustrative; not yet approved) |
| reservations | Empty; populate from a private inventory |
| valid-lifetime / renew-timer / rebind-timer | 3600 / 900 / 1800 seconds |

The sample 40-address pool deliberately avoids the existing gateway
dynamic pool (.64–.253) and known G3 and gateway IPs. It is **not a claim
that these addresses are free or sufficient**. Inventory all live leases,
reservations and manually assigned addresses (including the future Pi).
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
prefix, gateway and independently working host DNS on the G3 (and Pi
before HA). Preserve SSH/Tailscale access and the existing LAN address.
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

After approval, manually create the private config and lease directories
under a persistent host root using appropriately restricted permissions,
copy the sample into the private directory as kea-dhcp4.conf, and edit the
native settings. Do not overwrite existing files or leases. Ensure the
image's effective user can read the config and write the lease directory.
For native validation on the intended Linux host with the real interface
present, supply both the root and private service env files:

```bash
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env run --rm --no-deps \
  --entrypoint /usr/sbin/kea-dhcp4 kea -T /etc/kea/kea-dhcp4.conf
```

The second command runs only the native extended config check, not the
DHCP server. Kea -T loads hooks and checks database configuration but does
not bind listening/control sockets. No live validation or startup is
authorized by the PR. The same check must pass for the combined HA
configuration on each target. A successful parse cannot establish
broadcast reception, addresses in use or fault tolerance.

## Controlled migration (separate approval required)

1. Use the preflight inventory, independently verified static server IPs,
   a safe pool and verified DNS. Record exact gateway settings and retain
   a direct IP/local console management path. Ensure the gateway's
   DHCPv4 configuration can be restored and reserve a maintenance window.
2. Validate the private config, including interface, pool range, capacity,
   reservations and firewall behavior. Test DHCP on an isolated network
   using disposable leases before running on the home LAN.
3. With authorization, configure one Arcane project tracking main. Keep
   automatic deployment/redeploy disabled until the cutover is approved.
   Never start a duplicate Compose instance.
4. Disable AT&T DHCPv4 only now. Confirm there are no competing DHCP
   responders. Start the G3 Kea project through the approved manager.
   Keep the existing router as the default gateway.
5. Renew one test client's DHCP lease using its normal OS controls.
   Verify its address, mask, gateway, DNS, external browsing and HTTPS
   friendly URLs with VPN off. Inspect Kea logs and the persisted lease
   file locally. Also check Tailscale access and IPv6 DNS behavior.
6. Test renewal, reserved clients, and subsequent client joins. Renew
   more devices gradually. Verify service persistence on a controlled
   restart; monitor pool use and DNS availability. Do not expand the pool
   into outstanding gateway leases. Review old leases through expiry.

## Phase 2: future Pi hot standby

The native config/ha-hooks.example.json contains the two fields to add to
the Dhcp4 object on **both** peers. It is a JSON fragment, not a separate
server config or an automatically loaded file. Use it only when both
machines are ready for the separate HA migration.

- Confirm actual Pi LAN interface, static IP, time synchronization,
  supported native arm64 software and matching Kea version. Verify
  libdhcp_lease_cmds.so and libdhcp_ha.so are installed. These names are
  resolved within Kea's installed hook directory (in this image,
  /usr/lib/kea/hooks).
- Copy the reviewed primary config to the Pi, adapting its interface
  and local lease directory if needed. Add the fragment on both and
  replace the documentation-only 192.0.2.10 and 192.0.2.11 with the
  actual primary and standby IPs. Set this-server-name to primary on G3
  and standby on Pi. Keep roles, subnet IDs, pools, reservations and DNS
  options identical. If secondary AdGuard is operational and tested,
  advertise both DNS IPs in both peers' option-data; until then use only
  the G3 address. Clients can choose either DNS server at any time.
- Native HA uses hot-standby, a dedicated listener on each peer's
  TCP 8005 address, and lease updates / synchronization. No separate
  control agent or management HTTP endpoint is necessary. Before
  enabling the peer listeners, restrict inbound TCP 8005 on each server
  to the other server only, with no WAN or Tailscale port forwards.
  The fragment uses HTTP as a private, firewall-restricted lab example.
  For production use native mutual TLS (HTTPS peer URLs, trust-anchor,
  cert-file, key-file and require-client-certs=true in the HA relationship).
  Provision unique host certificates, trust anchors and keys privately
  and validate them; do not commit credentials or broaden listener access.
- Keep the primary's existing lease database intact when converting to
  HA. Preserve independent persistent data on both nodes; do not share
  a live CSV file over the network. Back up the current standalone
  config and lease database before a coordinated maintenance window.
  Stop standalone Kea before starting the coordinated HA pair. Verify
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

Back up the private config and lease directory, including CSV lease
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
