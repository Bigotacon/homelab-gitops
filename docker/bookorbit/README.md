# BookOrbit

Book library and reader. Access https://bookorbit.<base-domain>; use the bootstrap token to create the admin account. Books live in MEDIA_PATH/books; application and PostgreSQL data live under DOCKER_BASE_PATH/bookorbit. PostgreSQL is private and uses pg_isready. The upstream pg18-trixie database tag is OS/major pinned, not immutable; pin its verified digest before production. Verify the app's inherited health check at runtime. Optional TTS workers are excluded. [Upstream installation](https://bookorbit.app/installation).

Create proxynet if missing and prepare required host directories before deployment. Configure Arcane after PR approval. Verify authentication and functionality locally before production. Back up persistent data before upgrades.

## Configuration

1. Copy the environment file (only if .env does not already exist):
   ```bash
   cp .env.example .env
   ```

2. Edit the `.env` file with your specific values. Keep real credentials out of Git.

3. Deploy the service:
   ```bash
   docker compose up -d
   ```
