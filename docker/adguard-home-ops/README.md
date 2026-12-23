# AdGuard Home Ops (Linux LAN DHCP)

Alternative Compose definition for the existing Ops AdGuard Home instance.
Do **not** deploy a second instance or use this project on the production G3
DNS-only host. Keep the existing Arcane project identity and switch its Git
Sync Compose path to this directory after the preparation below. The existing
configuration and work paths are intentionally unchanged.

Admin: `https://adguard.${TRAEFIK_BASE_DOMAIN}` (e.g.
`https://adguard.ops-example.duckdns.org`).
Traefik remains on its own bridge and retains ports 80/443. Traefik 3.8.1
supports the Docker provider's explicit backend URL; it routes to the LAN
address and port 3380. Host networking is needed for DHCP broadcasts.
There are no published Docker ports in this variant.

## Required preparation before deployment

- Verify a genuinely static IPv4 address and a working default gateway on
  the Ops host. Set the host-scoped `HOST_LAN_IP` to that reserved private IPv4.
  This replaces `ADGUARD_DNS_BIND_IP` and `ADGUARD_WEB_BIND_IP` in Compose;
  it controls the DNS health probe and Traefik backend URL, not native YAML
  listeners. If rolling back to an older Compose revision, restore both old
  variables to their prior values before redeploying.
- Back up the existing AdGuard conf/work together with restrictive
  permissions. Do not overwrite its account information, filters or rules.
- Stop only the existing Ops AdGuard container before editing its YAML.
  Disable automatic redeploy temporarily so it cannot restart mid-edit.
  In the existing AdGuardHome.yaml, set `http.address` to the reserved LAN
  IPv4 with port 3380, `dns.bind_hosts` to only that IPv4, DNS port to 53, and
  keep `dhcp.enabled: false`. The Compose variables do not modify the YAML.
  Ensure no native TLS, encrypted DNS or other listener conflicts; do not
  bypass the existing host resolver. Validate with the image's
  `AdGuardHome --check-config` and confirm the target address belongs to
  the host before redeploying. Do not run the wizard again on existing data.
- Limit DNS/admin access to the trusted LAN and authorized Tailscale traffic
  using effective host firewall policy. Do not port-forward 53, 67 or 3380.
  Check that Traefik can reach the private backend.
- Change the Ops Git Sync path only. Keep the original bridge definition on
  the G3. Validate the project and redeploy Ops in Arcane with DHCP disabled.

## Cutover (separate approved maintenance step)

Verify both DNS servers answer public lookups and both friendly URL zones over
UDP/TCP. Verify local and Tailscale HTTPS access without ignoring TLS errors.
Configure the Pi's actual interface (Wi-Fi initially; prefer Ethernet).
Record all old leases/reservations and choose a contiguous DHCP pool that
excludes both servers, the router, and all other fixed addresses. Do not reuse
unexpired leases blindly. Configure the router as default gateway. The
native YAML `dhcp.dhcpv4.options` accepts `6 ips <ops-ip>,<prod-ip>` to
advertise both internal DNS resolvers. Keep DHCPv6/RA changes out of scope
until separately reviewed. Check clients' IPv6 DNS advertisements for bypass.

Only after a successful isolated DHCP test and explicit cutover approval:
turn off the router's DHCPv4, confirm no competing servers, then enable
Ops DHCP. Verify a test client's address, gateway, both DNS addresses,
internet, local HTTPS, and renewals. There is no automatic DHCP failover.
Clients may use either advertised DNS resolver. On failure, disable Ops
DHCP before restoring router DHCP; renew client leases. To reverse the
host-network migration, stop Ops AdGuard, restore the original YAML from
backup and select the original Compose path, then redeploy.

See [AdGuard Docker documentation](https://github.com/AdguardTeam/AdGuardHome/wiki/Docker)
and [DHCP options](https://github.com/AdguardTeam/AdGuardHome/wiki/DHCP).
