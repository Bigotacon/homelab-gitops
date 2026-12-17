# AGENTS.md

## Project overview

This repository manages self-hosted Docker Compose projects using Arcane GitOps. Develop on the gaming PC using Docker Desktop/WSL; production is the Linux GMKtec G3. Main is the production source of truth. Prefer maintained community tools and native features over custom code.

Adapted from [locus313/homelab-gitops AGENTS.md](https://github.com/locus313/homelab-gitops/blob/main/AGENTS.md). These rules describe the intended architecture; inspect actual files and deployment state before claiming a capability is implemented.

## Hard rules

- Never use latest image tags. Pin a published version, preferably with its verified digest; never invent a digest.
- Use ${DOCKER_BASE_PATH} for persistent application data, ${MEDIA_PATH} for shared media, and ${TRAEFIK_BASE_DOMAIN} for routed hostnames. Container-internal paths are image-specific.
- Use America/Chicago for TZ where supported. Use PUID/PGID only where supported by the image.
- Route web interfaces through Traefik on external proxynet where applicable. Use the configured DuckDNS certificate resolver (duckdns). Document network exceptions and required direct ports; bind optional local UI ports to loopback.
- Never commit secrets, real .env files, credentials, private keys or backup data. Use dummy values in .env.example and environment-specific secrets outside Git.
- Do not introduce Terraform, dedicated staging VMs, SSO/LDAP or custom deployment frameworks without approval.
- Never merge to main or modify a production host without explicit approval.

## Repository structure

Each docker/<service-name>/ project contains docker-compose.yml, .env.example (all referenced variables with safe placeholders and explanations), and README.md (purpose, setup, access, dependencies, persistent data and exceptions). Related containers may share a project when lifecycle or networking requires it.

## Build and run

Create proxynet once per host with docker network create proxynet if absent. Bootstrap Traefik and Arcane independently. Configure Arcane Git Sync and environment variables through Arcane; do not start a duplicate copy of an Arcane-managed project.

For local testing, work from a feature branch created from main. In the project directory, copy .env.example to .env only if .env does not exist, fill in local values, and run docker compose up -d. Never overwrite local secrets.

## Testing and CI

This is a configuration repository. Prefer fast static validation over a mandatory staging VM or custom integration framework.

- Validate changed Compose files with docker compose --env-file .env.example -f docker-compose.yml config --quiet from each project directory. Use required-variable syntax for mandatory inputs.
- Run yamllint, Gitleaks and Trivy where available. Planned GitHub Actions checks apply equally to human and dependency PRs targeting main.
- Use image-provided health checks where available; otherwise verify the endpoint and command exist before defining a healthcheck. Use service_healthy dependencies only where appropriate within a project.
- Report checks actually executed, failures and unavailable checks. Static validation is not runtime or integration testing.
- Runtime access is read-only by default. Ask for approval before host-changing commands, including restarts, deployments and restores.

## Docker conventions

Use pinned images, container names matching service names where practical, restart: unless-stopped, persistent volumes, and proxynet for routed services. Set traefik.enable=true explicitly for intended routed services, traefik.docker.network=proxynet where applicable, Host rules using the base-domain variable, websecure, TLS and the correct internal load-balancer port. Inspect existing Traefik configuration rather than guessing resolver names.

Document exceptions such as VPN namespace sharing (Gluetun with qBittorrent/slskd), peer-to-peer ports (Syncthing), database-only networks and hardware acceleration. Do not attach VPN-dependent clients directly to an alternate network that bypasses their VPN. Keep database ports private.

## Change cascade

When changing Compose variables, update .env.example and README. When changing internal ports or names, update routing labels, related service connections and documentation. Preserve persistent paths and existing user configuration unless migration is explicitly planned. Verify image documentation for environment variables, volumes and health checks.

## Git and release policy

Create short-lived feature branches from main. Use Conventional Commits: type(scope): description (e.g. feat(docker/jellyfin): add health check). Open PRs to main and require static checks and manual merge approval. Do not enable automatic merging. Arcane deploys main after approved merges.

Use Renovate instead of Dependabot. Planned configuration inherits config:best-practices, pins digests, delays ordinary patch updates 3 days, minor updates 7 days and major updates 14 days with dashboard approval. Expedite confirmed urgent security fixes; do not assume Renovate detects every container CVE. Verify registry timestamp support. Review release notes and migration requirements before merging.

Retain automated changelog generation on main, following the upstream changelog workflow/script pattern where applicable. Avoid duplicate entries and workflow loops; do not allow changelog automation to bypass approval for deployment changes. Changelog automation is planned until implemented and verified.

## Runtime monitoring and recovery

Prefer Docker health checks, Arcane Auto-Heal, Uptime Kuma and Beszel for runtime monitoring. These are not guarantees of integration correctness. Use Zerobyte for encrypted, application-consistent configuration and database backups; verify restore procedures. Before risky upgrades, verify recoverability. Roll back via reviewed Git revert and Arcane sync; assess database migrations before reverting images or restoring data. Do not automate destructive restores.

## Adding a service

Create the three project files together, verify upstream image documentation and pinned version, document dependencies and access, validate configuration, and open a PR. Configure Arcane only after approval. Report any missing prerequisites or untested behavior.

## Local troubleshooting

- Gordon AI may be used for local Docker diagnostics.
- Follow all repository conventions in AGENTS.md.
- Review proposed commands before execution.
- Never modify production through Gordon.
- Persist configuration changes through Git.
- Do not enable automatic command approval.
- Do not use AI as a substitute for deterministic CI checks.
