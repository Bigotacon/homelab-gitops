# AGENTS.md

## Project Overview

`homelab-gitops` manages self-hosted Docker Compose services with Arcane GitOps. Development uses Docker Desktop/WSL on the gaming PC; production uses Linux on the GMKtec G3. Main is the production source of truth.

Adapted from [locus313/homelab-gitops](https://github.com/locus313/homelab-gitops/blob/main/AGENTS.md).

**Hard rules:**
- Never use `latest` — pin a published version, preferably with a verified digest.
- Never hardcode data paths or domains — use `${DOCKER_BASE_PATH}`, `${MEDIA_PATH}` and `${TRAEFIK_BASE_DOMAIN}`.
- Route web interfaces through Traefik, with documented exceptions.
- Use `America/Chicago` for TZ where supported.
- Never commit secrets, real .env files, private keys, backups or raw diagnostics.
- Prefer native features; no Terraform, staging VMs, SSO/LDAP or custom deployment frameworks without approval.
- Never introduce custom environment or Compose interpolation variables (including proxy authentication variables) without explicit owner approval. Use documented upstream settings and existing approved shared variables only. Do not make optional settings mandatory or add new middleware, scripts or containers as a workaround without approval. If a new variable or security exception is necessary, explain the reason and ask before implementing it.
- Never merge to main or change production without explicit approval.

## Repository Structure

```
homelab-gitops/
├── docker/
│   └── <service-name>/
│       ├── docker-compose.yml
│       ├── .env.example
│       └── README.md
├── .github/
│   └── workflows/
├── AGENTS.md
└── README.md
```

Inspect actual configuration and runtime state before claiming planned features are deployed.

## Tech Stack

| Layer | Technology |
|---|---|
| Container orchestration | Docker Compose, Arcane GitOps |
| Reverse proxy / TLS | Traefik, DuckDNS DNS-01 |
| Container network | External bridge `proxynet` |
| Availability / resources | Uptime Kuma, Beszel |
| Recovery | Arcane Auto-Heal, Zerobyte backups |
| Dependency updates | GitHub Dependabot |
| Validation | Compose, yamllint, Gitleaks, Trivy |
| Commit convention | Conventional Commits |

## Build & Run

Create the shared network once if absent:

```bash
docker network create proxynet
```

Run a service manually for local testing or bootstrap. Do not start a second copy of an Arcane-managed project.

```bash
cd docker/<service-name>
# Copy .env.example to .env only if .env does not exist.
# Fill in local values without overwriting existing secrets.
docker compose --env-file ../../.env --env-file .env up -d
```

Supply both environment files to Compose commands requiring interpolation. Bootstrap Traefik and Arcane independently.

**Runtime access:** Read-only by default. Explicit deployment or B2G repair requests authorize routine changes within their scope; otherwise ask before host changes. Destructive operations, restores and production changes require explicit approval. Use the correct WSL or PowerShell syntax.

## Testing

This is a configuration repository — prefer static validation over a mandatory staging VM or custom integration framework.

| Check | Command |
|---|---|
| Compose | `docker compose --env-file .env.example -f docker-compose.yml config --quiet` from the project directory |
| YAML, secrets, images | Run yamllint, Gitleaks and Trivy where available; inspect CI workflows for exact checks |

Validate `docker/vpn` as a unit, not its included components independently. Report checks actually run, failures and unavailable checks. Trivy vulnerability findings are currently advisory. Static validation and container health do not prove functional integration.

### Pre-PR validation

- For every changed Compose project, compare all required interpolation variables (including newly referenced existing shared variables) against its standalone `.env.example`. Use safe nonempty placeholders; never copy production credentials. Do this even for volume-only or label-only changes.
- Before pushing, run both `docker compose --env-file .env.example -f docker-compose.yml config --quiet` and `docker compose --env-file .env.example -f docker-compose.yml config --images` from each affected project directory in a clean environment, without relying on exported production values or the root .env. Check the existing workflow definitions for additional requirements.
- If Docker Compose is unavailable, perform the variable audit, explicitly report the local validation limitation, and verify the GitHub Actions results for the final PR head before reporting the PR ready for merge. Inspect failing job logs, fix the underlying error and recheck the updated head. Do not weaken or skip scans to make them pass.

## Key Patterns and Conventions

### Standard Docker Service Pattern

Use [Radarr](docker/radarr/docker-compose.yml) as a reference for ordinary routed services: pinned image, container name, `restart: unless-stopped`, external `proxynet`, environment-based volumes, loopback UI port where needed, and Traefik labels using the base-domain variable, websecure, TLS, duckdns and the correct internal port. Use the provider's default network unless intentionally overriding it.

Adapt image-specific paths and variables; do not copy Radarr's health endpoint or other service-specific settings. Prefer image-provided health checks; verify the command and endpoint before adding a custom check. Use `service_healthy` dependencies where appropriate.

### Exceptions to the Standard Pattern

| Service | Exception |
|---|---|
| VPN / Gluetun | Native Compose include; qBittorrent and slskd share the VPN namespace; never bypass it |
| Syncthing | Direct peer-to-peer ports |
| Databases | Private networks and ports |
| Arcane / Traefik | Independent bootstrap |
| Pi-hole | LAN DNS access and port-conflict checks |
| Hardware acceleration / agents | Follow image-specific device and permission requirements |

### Common Environment Variables

| Variable | Purpose |
|---|---|
| DOCKER_BASE_PATH | Persistent application data |
| MEDIA_PATH | Shared media and downloads |
| PUID / PGID | Ownership, where supported |
| TZ | America/Chicago |
| TRAEFIK_BASE_DOMAIN | Routed service base domain |
| HOST_LAN_IP | Reserved private LAN IPv4, scoped per host; loopback for local-only setup |

Use required-variable syntax for mandatory inputs. Container paths are image-specific; preserve shared download paths and existing data.

### Storage mount policy

- Allow ordinary internal application data directories under `${DOCKER_BASE_PATH}` to be created automatically using standard Compose bind syntax by default.
- Disable automatic directory creation for `${MEDIA_PATH}` binds and existing data sources (for example backup inputs), so missing storage is not silently replaced with an empty directory.
- Document image-specific ownership requirements and any necessary one-time provisioning for non-root applications. Do not add custom provisioning scripts, containers or variables to bypass these requirements without owner approval.

### Commit Convention

`<type>(<scope>): <description>`

Example: `feat(docker/jellyfin): add initial stack`.

## CI/CD

Use short-lived feature branches from main, PRs with static checks, and manual merge approval. No permanent dev branch or automatic merging. Arcane deploys main after approved merges; configure Git Sync and environment variables through Arcane.

**Dependabot:** Use GitHub-native Dependabot for Docker Compose and GitHub Actions updates. Keep `.github/dependabot.yml` aligned with actual Compose project directories. Review updates through pull requests; do not enable automatic merging. Keep major-version updates subject to manual review. Confirm Dependabot has produced valid update PRs before disabling or uninstalling any remaining Renovate GitHub App integration.

**Changelog:** Follow the upstream workflow/script pattern on main where implemented; avoid duplicate entries, workflow loops and bypassing deployment approval.

## Adding a New Docker Service

Create these three files together:

1. `docker/<service-name>/docker-compose.yml` — follow the standard pattern and upstream image documentation.
2. `docker/<service-name>/.env.example` — every referenced variable with safe descriptive placeholders.
3. `docker/<service-name>/README.md` — purpose, actual development URL, portable access example, prerequisites, dependencies, persistent data and exceptions.

Validate the project, report untested behavior and open a PR. Configure Arcane only after approval.

### Change Cascade

| When you change... | Also update... |
|---|---|
| Compose environment variables | .env.example, README, Arcane variables where applicable |
| Internal port | Traefik load-balancer port, related connections |
| Service/container name | Routing, related connections, documentation; preserve existing data paths unless migration is planned |

## Common Pitfalls

- Inspect Git tracking, actual files and running services before making changes. Adopt healthy installations without replacing or renaming them; repair broken services with the smallest necessary change.
- Missing proxynet, hardcoded paths/domains, latest tags and missing example variables.
- Unverified health endpoints; unhealthy containers do not automatically restart solely because of a health check.
- Uptime Kuma installation does not prove monitors or notifications are configured. Verify separately.
- Before risky upgrades, verify encrypted, application-consistent Zerobyte backups and restore procedures. Roll back through reviewed Git revert and Arcane sync; assess database migrations first.
- Keep runtime data, temporary scripts and diagnostics outside Git.

## B2G (Batch to Git)

Use only when explicitly invoked (see README.md). Batch agreed tasks, show progress, continue independent checks, and stop for genuine blockers or destructive decisions. Prefer native tools; no permanent custom scripts without approval, retaining the two approved G3 provisioning scripts.

Publish only sanitized summaries to Bigotacon/b2g, never this infrastructure repository. Keep raw logs, inspect JSON, credentials, local environment files and backups private. Retrieve reports directly and preserve local reports if publishing fails. Distinguish repository onboarding, deployment and application configuration; report blockers and checks not performed.
