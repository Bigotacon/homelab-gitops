# AdGuard Home

Home clients ask AdGuard Home for DNS. A wildcard rewrite points service names
at Traefik's LAN IPv4, where the HTTPS hostname selects the existing router.
Other names go to Cloudflare. DuckDNS DNS-01 still handles certificates.
No Tailscale client is required at home. DHCP stays on the router.

Admin URL: [development](https://adguard.dev-picaro-house.duckdns.org)
or `https://adguard.${TRAEFIK_BASE_DOMAIN}`. Use one instance per DNS host.
This project provisions the container. Complete the native wizard and DNS
settings below on each new installation before advertising it to clients.

## Preflight on the target host

Reserve stable addresses for the DNS and Traefik hosts (they can be the same).
For production, also record the stable Tailscale IPv4 assigned to this host and
confirm tailscaled is connected (`tailscale ip -4`). Check that all three
host addresses are present before deployment. Keep the original DNS settings
until the local and remote tests pass.
Record the router's current LAN DHCP DNS, IPv6 advertisements and lease time.
Record the current status and certificate of an existing route such as Jellyfin.
Keep an IP-based management path available during testing.

```powershell
# Windows host, even when running Compose from WSL
Get-NetTCPConnection -State Listen -LocalPort 53,1053,2053,3300,3380 -ErrorAction SilentlyContinue
Get-NetUDPEndpoint -LocalPort 53,1053,2053 -ErrorAction SilentlyContinue
docker network inspect proxynet
docker ps --format 'table {{.Names}}\t{{.Ports}}'
```

```bash
# Ubuntu / Raspberry Pi OS
sudo ss -lntup '( sport = :53 or sport = :1053 or sport = :2053 or sport = :3300 or sport = :3380 )'
resolvectl status  # where systemd-resolved is installed
docker network inspect proxynet
docker ps --format 'table {{.Names}}\t{{.Ports}}'
```

Check wildcard and specific listeners. Windows Internet Connection Sharing,
VPN clients and other DNS servers may claim 53. Identify the owning PID
with `Get-Process -Id <PID>`. Docker Desktop must publish on the Windows
LAN address, not a transient WSL address. Verify from another device.
Ubuntu's systemd-resolved stub on 127.0.0.53 can often coexist with a
specific loopback or LAN bind. If ports overlap, resolve the conflict or choose another
host before starting. Leave host DNS and systemd-resolved intact.

Use the existing external bridge `proxynet` (create once with
`docker network create proxynet` if absent). Traefik must share it for HTTPS.
Check that its subnet does not overlap LAN or remote routes. Only trusted
containers should join it, since peers can reach internal ports directly.

## Bootstrap privately

From this directory, use the shared root .env and a private service .env.
Copy .env.example only if .env is absent. Remove duplicate shared settings
from the service file to avoid overriding the root values.

| Input | Value |
| --- | --- |
| DOCKER_BASE_PATH | Writable persistent root on the Docker host, accessible from WSL or Linux |
| TZ | America/Chicago |
| TRAEFIK_BASE_DOMAIN | Active DuckDNS base without scheme or wildcard |
| ADGUARD_DNS_BIND_IP | Keep 127.0.0.1 for the direct local listener |
| ADGUARD_DNS_LAN_BIND | Reserved LAN IPv4 followed by :53 in production; loopback :1053 for development |
| ADGUARD_DNS_TAILSCALE_BIND | This host's Tailscale IPv4 followed by :53 in production; loopback :2053 for development |

The additional endpoints include the host port, not the container port.
Both TCP and UDP are published to internal DNS port 53. Keep the endpoints
distinct. The loopback-only alternate ports avoid requiring live LAN or
Tailscale interfaces for Windows/WSL development or static CI validation.
Reserve these ports too, or choose unused loopback ports for development.
The existing single-bind variable remains compatible with earlier deployments.
Use actual addresses in Arcane's private environment values, never in Git.
A missing Tailscale interface can prevent Docker from publishing its address;
check that Tailscale is online after host reboots before retrying the project.

Never supply a public IP or 0.0.0.0. Use a private LAN IPv4 or the host's
assigned Tailscale IPv4 for the respective endpoint. Compose cannot validate
address ownership or trust. Before LAN or Tailscale binding, restrict inbound TCP and UDP
53 to trusted LAN and authorized tailnet sources in Docker-aware firewall rules
(and Tailscale grants/ACLs) or Windows Defender
Firewall. Verify effective policy because Docker publishing can bypass UFW.
Block WAN and guest traffic, avoid port forwards and keep Traefik admin
access private. No IPv6 or DHCP port is published here.

```bash
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

Use only one deployment manager. For Arcane, supply equivalent variables
after approval and redeploy through Git Sync instead of starting a second copy.

1. Open <http://127.0.0.1:3300> locally. On a headless host use
   `ssh -L 3300:127.0.0.1:3300 -L 3380:127.0.0.1:3380 user@dns-host`.
   Complete setup promptly on a trusted bridge. Host port 3300 avoids Beszel.
2. Choose all IPv4 interfaces **inside the container** for web HTTP port **80**
   and DNS port **53**. Create a unique native administrator and strong password.
   Leave DHCP disabled. Traefik terminates TLS on websecure using duckdns.
   Host 80 and 443 remain with Traefik. If the wizard redirects to the wrong
   port, sign in at <http://127.0.0.1:3380> for recovery and initial configuration.
3. In Settings → DNS settings replace upstream servers with the following,
   one per line. Clear unwanted fallbacks, test upstreams and save.

   ```text
   1.1.1.1
   1.0.0.1
   ```

4. Under Filters → DNS rewrites add `*.${TRAEFIK_BASE_DOMAIN}` with the
   **Traefik LAN IPv4** as the answer. Substitute the actual domain manually.
   Compose expands labels only. AdGuard stores this rule in its own configuration.
   Keep rewrites enabled. Disable optional DNS blocklists for initial tests.
   The rule covers unknown subdomains too. Add a separate apex record only
   if needed. Review any subdomains that need public answers.
5. Under DNS access settings allow loopback and trusted client subnets.
   Check observed source addresses in the query log before tightening access.
   Desktop or bridge NAT may show a gateway instead of each client. Keep the
   host firewall in place. The local nslookup probe expects a successful empty
   answer for healthcheck.adguardhome.test. It can fail until setup finishes
   and does not verify upstream connectivity.

## Test before changing DHCP

Run first against loopback. Set ADGUARD_DNS_LAN_BIND to the reserved LAN
IPv4 plus :53 and ADGUARD_DNS_TAILSCALE_BIND to the host's Tailscale IPv4
plus :53, redeploy through the existing Arcane project, and run from another
LAN device with Tailscale off. Set shell variables to the actual resolver,
base domain and Traefik address. Use dig from Linux or WSL.

```bash
dig @"$DNS_IP" example.org A +notcp +ignore
dig @"$DNS_IP" example.net A +tcp
dig @"$DNS_IP" "probe.$TRAEFIK_BASE_DOMAIN" A +notcp +ignore
dig @"$DNS_IP" "probe.$TRAEFIK_BASE_DOMAIN" A +tcp
dig @"$DNS_IP" "jellyfin.$TRAEFIK_BASE_DOMAIN" AAAA
curl --resolve "jellyfin.$TRAEFIK_BASE_DOMAIN:443:$TRAEFIK_IP" -I "https://jellyfin.$TRAEFIK_BASE_DOMAIN/"
docker inspect --format '{{.State.Health.Status}}' adguard-home  # Docker host only
```

Require NOERROR with public addresses for external queries and the same
Traefik IPv4 for both probes. Check for unexpected public AAAA answers.
Confirm an untrusted network cannot query the resolver. On one test client
temporarily select only this resolver, open the admin and existing Jellyfin
HTTPS URLs without certificate warnings and compare to baseline. Check query
logs, authentication and persistence after a restart. Restore automatic DNS
on the test client. Stop rollout on any discrepancy.

## Household rollout and rollback

- In router **LAN DHCP option 6**, advertise only the tested DNS host IPv4.
  Keep DHCP enabled on the router. Leave WAN DNS separate. If the router
  only advertises itself, verify it can forward to AdGuard without a loop
  or DNS rebinding protection suppressing private answers. Never advertise
  Cloudflare directly as a secondary because clients can select it at any time.
- Review IPv6 RA/RDNSS and DHCPv6 DNS. Avoid competing resolvers that bypass
  split DNS. Use the IPv4 resolver on dual-stack clients until a separately
  secured IPv6 listener is tested. Check browser secure DNS, Private DNS and
  VPN overrides. Renew one lease, verify the assigned servers and repeat tests
  using the system resolver before renewing the rest.
- To roll back, restore previous router DNS and IPv6 advertisements first.
  Renew leases or reconnect Wi-Fi and flush caches (Windows
  `Clear-DnsClientCache`, Linux `resolvectl flush-caches` where available).
  Verify normal browsing and wait for remaining leases to switch before
  stopping AdGuard. For a Git rollback use a reviewed revert and Arcane sync.
  Preserve both data directories.

## Remote access and additional deployments

**Tailscale** — With the Tailscale bind configured, test DNS directly against
that address from an authorized tailnet client (UDP and TCP 53) before adding
it as a restricted nameserver for the actual TRAEFIK_BASE_DOMAIN without the
wildcard. Leave global DNS override off. The wildcard rewrite returns Traefik's
LAN IPv4, not its Tailscale IP. Advertise and approve a subnet route for that
LAN address (a /32 host route is sufficient when DNS and Traefik share a host).
Follow Tailscale's Linux forwarding prerequisites, preserve any existing routes,
and allow authorized clients TCP 443 to that LAN address. Check overlapping
subnets, firewall policy and source NAT. Enable Tailscale DNS and accept routes
on remote clients. Test off Wi-Fi using the OS resolver and HTTPS; a successful
DNS lookup alone does not prove the web route works. Remove the restricted
nameserver first if reverting. Do not publish DNS or HTTPS to the WAN for this
configuration. If router DHCP cannot distribute custom DNS, resolve that
separately before switching household clients to automatic DNS.

**Raspberry Pi 4** — Use the same multi-architecture image with a separate
reserved IP, local storage, proxynet and native account. Repeat setup and
point the rewrite to the G3 Traefik address. A separate Docker host has
no shared bridge with the G3. Use the SSH tunnel for Pi administration
unless a separate proxy with a distinct hostname is provisioned. Test each
resolver independently before advertising both via DHCP. Maintain settings
manually. DNS redundancy does not provide Traefik failover.

## Zerobyte

Back up `${DOCKER_BASE_PATH}/adguard-home/{conf,work}` together. The existing
Zerobyte mount exposes these as `/docker/adguard-home/conf` and
`/docker/adguard-home/work` on the same host. Include AdGuardHome.yaml,
accounts, rewrites, filters, statistics and query logs. Encrypt backups,
restrict access and store private environment values separately. Use a
consistent snapshot or a planned stop with alternate DNS available. Restore
both directories with original permissions into an isolated matching version
and verify login and DNS before cutover. Arrange independent backups on the Pi.

[Official image](https://hub.docker.com/r/adguard/adguardhome) ·
[Health probe](https://github.com/AdguardTeam/AdGuardHome/blob/v1.0.0/internal/dnsforward/process.go) ·
[Tailscale DNS](https://tailscale.com/kb/1054/dns)
