# AdGuard Home Sync

One instance on Ops, synchronizing **Ops → G3** every 15 minutes and at
startup. Ops is authoritative. Make future shared DNS changes there.
This is configuration replication, not a DNS proxy, load balancer or DHCP
failover mechanism. The G3 continues serving DNS independently if Ops fails.

The pinned upstream multi-architecture release is
[adguardhome-sync v0.10.3](https://github.com/bakito/adguardhome-sync/tree/v0.10.3).
The project uses its private default Compose network. The native readiness
endpoint is internal-only, with no published port or friendly URL. There is
no sync state that needs a persistent data volume.

## Prepare and deploy

1. Back up both existing AdGuard Home instances and compare settings. Ensure
   Ops contains **both** friendly URL zones and all wanted filters, upstream
   DNS and client rules. Synchronization can overwrite or remove replica
   entries not present on the origin. Verify host-specific upstream file
   paths, private reverse DNS and DNS access lists independently.
2. Confirm each friendly HTTPS route works with valid certificates.
   Set the origin and replica hostname/IP variables to the respective
   AdGuard HTTPS hostname and that Traefik host's private LAN IP. The explicit
   host mappings prevent circular dependence on the DNS being synchronized.
3. Set both native credentials as Ops-scoped secret variables in Arcane.
   Keep injection into every container disabled. Never commit real .env
   files. Scope the project and Git Sync to Ops only, and deploy once these
   prerequisites are met. Credentials are passed only to this container;
   administrators with Docker access can inspect its environment.
4. Check logs and the built-in readiness probe. Verify a newly added
   harmless DNS rewrite on Ops appears on the G3, then remove it from Ops
   and verify removal on the G3. Check DNS resolution of both friendly zones.

Replicated: upstream DNS settings, DNS rewrites, filter lists and custom rules,
blocked services, and client settings. Intentionally excluded: DHCP server
settings, static leases, DNS access lists, general/profile preferences, query
log/statistics configuration, TLS configuration and UI theme. Dynamic DHCP
leases are never a failover mechanism here. Per-host DNS listeners and
Traefik configuration are not synced. Review shared DNS configuration for
host-specific settings before first deployment.

Stop this project to pause sync. Restore the G3's pre-sync configuration
from a protected backup if necessary; leave the Ops DHCP service unaffected.
Never enable the G3 DHCP server.
