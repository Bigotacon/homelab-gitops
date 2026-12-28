# Webtop on demand

Single-user LinuxServer desktop for the G3 or Docker Desktop. Requires Docker Compose v2,
external proxynet, working DNS and Traefik with websecure and duckdns.
Access https://webtop.${TRAEFIK_BASE_DOMAIN}/ (development https://webtop.dev-picaro-house.duckdns.org/).

## Prepare once after approval

Use a checkout of approved main. From docker/webtop, create a private .env from
.env.example without overwriting existing settings. Match DOCKER_BASE_PATH, PUID,
PGID, TZ and TRAEFIK_BASE_DOMAIN to the host. Set WEBTOP_USER and a unique random
WEBTOP_PASSWORD from private storage. Never deploy the example values.
Set WEBTOP_ALLOWED_IPS to comma-separated trusted client CIDRs as seen by Traefik.
Prefer individual /32 addresses. Verify source addresses when using subnet routing
or Docker Desktop because NAT can make several clients appear identical.

```sh
docker compose --env-file ../../.env --env-file .env --profile desktop config --quiet
docker compose --env-file ../../.env --env-file .env --profile desktop create webtop
```

Create leaves the container stopped. Start and stop the existing webtop container
in Arcane from your phone, or use docker start webtop and docker stop webtop.
Opening the URL cannot wake it. Save work before stopping. Closing a tab leaves it running.
The desktop profile and restart policy keep it out of default startup and reboot.
Use container controls only. Do not register a second automatic Git Sync deployment
or enable auto-heal. A profile-only project can report no services selected on plain up.
After an approved update, stop it, refresh main and repeat the create command.

## Verify and recover

Check that the stopped route is unavailable, start and confirm HTTPS prompts for
credentials, reject access from an unlisted client and test keyboard input.
Save a file under /config, stop, start and verify persistence. Stop after testing.
If access fails, check docker logs webtop and the client address before changing the list.
Back up the private webtop/config directory under DOCKER_BASE_PATH with Zerobyte
while stopped. Restore it with matching ownership. Files outside /config may be lost.

Keep access private. The terminal has elevated rights inside the container.
Other proxynet peers can reach the internal listener directly. Keep authentication
enabled. No host ports, Docker socket, media mounts or GPU access are needed.
Limits are two CPUs and 3 GiB RAM with a 1 GiB shared memory ceiling.
