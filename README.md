# homelab-gitops
## Standard service pattern
Most services follow this Docker Compose structure:
```yaml
services:
  service-name:
    image: vendor/image:1.2.3      # pinned — never 'latest'
    container_name: service-name
    restart: unless-stopped
    networks:
      - proxynet
    volumes:
      - ${DOCKER_BASE_PATH}/service-name:/config
    environment:
      PUID: ${PUID}
      PGID: ${PGID}
      TZ: ${TZ}
    labels:
      - traefik.enable=true
      - traefik.http.services.service-name.loadbalancer.server.port=8080
      - traefik.http.routers.service-name.rule=Host(`service-name.${TRAEFIK_BASE_DOMAIN}`)
      - traefik.http.routers.service-name.entrypoints=websecure
      - traefik.http.routers.service-name.tls=true
      - traefik.http.routers.service-name.tls.certresolver=cloudns

networks:
  proxynet:
    external: true
```

## Getting Started

### Prerequisites

- Docker 20.10+ and Docker Compose v2
- A domain name with DNS manageable via [CloudNS](https://cloudns.net) (for Let's Encrypt DNS-01)
- Git

### 1. Create the shared network

Traefik and its routed services use the `proxynet` network. Create it once before deploying them:

```bash
docker network create proxynet
```

> [!IMPORTANT]
> Services that require this network cannot start without it.

### 2. Clone and configure Traefik

Traefik **must be deployed first** — it is the routing and TLS layer every other service depends on.

```bash
git clone https://github.com/your-username/homelab-gitops.git
cd homelab-gitops/docker/traefik
cp .env.example .env
# Edit .env: set TRAEFIK_BASE_DOMAIN, CLOUDNS_SUB_AUTH_ID, CLOUDNS_AUTH_PASSWORD
docker compose up -d
```

Verify Traefik is healthy and check its logs for routing and certificate errors. The dashboard is disabled.

### 3. Deploy other services

For the managed environment, bootstrap [Arcane](docker/arcane/) and the
[dh01 agent](docker/arcane-agent/) independently, then configure Git syncs and
environment variables through [terraform/arcane](terraform/arcane/README.md).
Review the plan before enabling a sync and verify the project after applying.
Portainer's stopped containers, data, and Terraform state remain available for
rollback; see its [retirement instructions](docker/portainer/README.md).

For isolated local testing or manual bootstrap, a service can instead be started
with Compose. Do not start a second copy of an Arcane-managed project:

```bash
cd docker/<service-name>
cp .env.example .env
# Edit .env with your values
docker compose up -d
```

## Configuration

### Common environment variables

Common variables used by services include:

| Variable | Description | Example |
|----------|-------------|---------|
| `DOCKER_BASE_PATH` | Root path for all service data volumes | `/docker` |
| `PUID` | Host user ID for file ownership | `1000` |
| `PGID` | Host group ID for file ownership | `1000` |
| `TZ` | Timezone — always `America/Los_Angeles` | `America/Los_Angeles` |
| `TRAEFIK_BASE_DOMAIN` | Base domain used in Traefik routing rules | `home.example.com` |

# Project Structure

```
homelab-gitops/
├── docker/                     # One directory per service
│   ├── traefik/                # Reverse proxy (deploy first)
│   │   ├── config/
│   │   │   ├── traefik.yaml    # Static configuration
│   │   │   └── dynamic/        # Dynamic routing files
│   │   └── docker-compose.yml
│   └── <service>/
│       ├── docker-compose.yml
│       ├── .env.example
│       └── README.md
├── terraform/
│   ├── homelab/                # VMs: ScaleComputing + Proxmox
│   ├── arcane/                 # Arcane Git syncs and environment variables
│   ├── modules/
│   │   ├── portainer-stack/    # Portainer GitOps stack module
│   │   ├── proxmox-vm/         # Proxmox VM module
│   ├── templates/              # Starter workspaces
│   └── test/                   # Module test workspace
├── docs/
├── CODING_STANDARDS.md         # Review rules
├── .github/
│   ├── workflows/              # CI/CD pipelines
│   ├── scripts/                # Automation helpers
│   └── copilot-instructions.md # AI coding guidelines
└── CHANGELOG.md
```

---