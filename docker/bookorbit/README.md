# BookOrbit

Book library and reader. Access https://bookorbit.<base-domain>; use the bootstrap token to create the admin account. Books live in MEDIA_PATH/books; application and PostgreSQL data live under DOCKER_BASE_PATH/bookorbit. PostgreSQL is private and uses pg_isready. The upstream pg18-trixie database tag is OS/major pinned, not immutable; pin its verified digest before production. Verify the app's inherited health check at runtime. Optional TTS workers are excluded. [Upstream installation](https://bookorbit.app/installation).

## Setup
Create proxynet if missing. Copy .env.example to .env only if absent, replace placeholders and create required host directories. Keep real credentials out of Git. From this directory run:

```sh
docker compose --env-file .env.example config --quiet
docker compose up -d
```

Use local development first; configure Arcane after PR approval. No router forwarding is required for web access on LAN/Tailscale. Verify authentication and functionality before production. Back up persistent data before upgrades.
