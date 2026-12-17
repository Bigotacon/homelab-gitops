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
      - traefik.http.routers.service-name.tls.certresolver=duckdns

networks:
  proxynet:
    external: true
```

## Installation

### Fresh Ubuntu Server (production)

Install the minimum prerequisites, clone the repository, and run the host bootstrap:

```bash
sudo apt update
sudo apt install -y git ca-certificates

git clone https://github.com/Bigotacon/homelab-gitops.git
cd homelab-gitops

sudo bash scripts/bootstrap.sh
```

> [!NOTE]
> The bootstrap script is planned on this feature branch and is not implemented yet. Do not run the final command until it is available.

The bootstrap will prepare Docker, Compose, Tailscale, the shared network, and required host directories and permissions. Application deployment and secrets remain separate.

For an existing Docker host or local development, use the manual steps below. Once the production bootstrap is complete, skip the network creation and repository clone steps below if already completed.

## Getting Started

### Prerequisites

- Docker 20.10+ and Docker Compose v2
- A domain name managed via [DuckDNS](https://www.duckdns.org/) (for Let's Encrypt DNS-01)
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
git clone https://github.com/Bigotacon/homelab-gitops.git
cd homelab-gitops/docker/traefik
cp .env.example .env
# Edit .env: set TRAEFIK_BASE_DOMAIN, the DuckDNS token (see the Traefik environment example)
docker compose up -d
```

Verify Traefik is healthy and check its logs for routing and certificate errors. The dashboard is disabled.

### 3. Deploy other services

Bootstrap [Arcane](docker/arcane/) independently, then configure Git Sync to follow main on the production G3. Configure environment variables and secrets in Arcane outside Git. Develop on short-lived feature branches locally and merge reviewed PRs into main.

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
| `TZ` | Timezone — always `America/Chicago` | `America/Chicago` |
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
└── AGENTS.md                   # Repository conventions and planned CI/CD policies
```

---