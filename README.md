# homelab-gitops

## B2G (Batch to Git)

B2G is an optional troubleshooting and operational workflow invoked explicitly by the user. It combines agreed tasks and verification into one batch, displays live progress, and publishes a sanitized report to [Bigotacon/b2g](https://github.com/Bigotacon/b2g) for review. Keep credentials, raw logs, backups and private application data local. Never publish diagnostic reports to this infrastructure repository. B2G does not authorize unrelated changes, destructive operations or automatic merges. Normal service onboarding and PR work do not require B2G.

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

### 1. Download Ubuntu Server and prepare installation media

- Download **Ubuntu Server 26.04 LTS (amd64 / Intel or AMD 64-bit)** from [Ubuntu Server downloads](https://ubuntu.com/download/server). Use the latest 26.04 point release, not Ubuntu Desktop or 26.10.
- Verify the ISO checksum against SHA256SUMS from [Ubuntu releases](https://releases.ubuntu.com/).
- On Windows, use [Rufus](https://rufus.ie/) to write the ISO to an empty USB drive (8 GB or larger). Select the correct USB device; writing the image erases it. Use UEFI/GPT if prompted and follow the image writer's recommended ISO settings.
- Connect Ethernet, a monitor and keyboard to the G3. Boot from the USB using the firmware boot menu. For a test VM, attach the ISO as virtual optical media instead.

### 2. Ubuntu installer choices

Ubuntu Server is already headless (no desktop environment). Choose the regular server installation, not the minimized variant. Screen names may vary slightly by installer release. See the [official Ubuntu installation guide](https://ubuntu.com/server/docs/basic-installation/) and [illustrated screen-by-screen installer guide](https://discourse.ubuntu.com/t/screen-by-screen-installer-guide/16690) for visual references.

| Installer screen | Selection |
|---|---|
| Boot menu | Try or Install Ubuntu Server |
| Language / keyboard | English / US, or your preference |
| Installer update | Update if offered |
| Installation type | Ubuntu Server (standard); leave third-party drivers unchecked unless required |
| Network | Wired Ethernet, automatic DHCP; reserve the IP on the router afterward |
| Proxy | Blank |
| Ubuntu mirror | Default; allow the mirror check to finish |
| Guided storage | Select the intended OS NVMe only; use entire disk for a dedicated fresh server |
| LVM | Leave enabled if offered; review the logical volume size and expand it if needed before confirming |
| Disk encryption | Off for unattended reboot unless you have a separate unlock plan |
| Profile | Hostname `homelab-prod`, your own non-root admin username (e.g. `josh`), strong password |
| Ubuntu Pro | Skip for now |
| SSH setup | Install OpenSSH server; import your trusted SSH public key if available. Use key authentication and disable password authentication once key access is verified |
| Featured server snaps / additional software | Select none; continue with Done |
| Installation complete | Reboot and remove the USB |

On the **Featured server snaps** screen, leave every checkbox empty and select **Done**. This is the optional software selection screen; do not install Docker or other services here. The bootstrap handles those dependencies.

**Warning:** Confirm the disk model and capacity before accepting storage changes. Installing to the entire OS disk erases Windows and all data on that disk. Back up anything needed first; do not select a media disk. No Docker, Kubernetes, Nextcloud or other optional server packages are needed in the installer. Bootstrap installs our required software.

### 3. First boot

Log in locally, run `hostname -I` to find the LAN IP, then test SSH from another device using `ssh <username>@<LAN-IP>`. Do not forward SSH or application ports on the home router. Once SSH works, the monitor and keyboard can be removed.

Connect the intended external media drive after installation. Do not format existing media. The storage script below detects a single USB disk with a supported filesystem.

### 4. Run host bootstrap

Install the minimum prerequisites, clone the repository, and run the host bootstrap:

```bash
sudo apt update
sudo apt install -y git ca-certificates

git clone https://github.com/Bigotacon/homelab-gitops.git
cd homelab-gitops

sudo bash scripts/bootstrap.sh
sudo bash scripts/setup-storage.sh
```

> [!IMPORTANT]
> Ubuntu 26.04 LTS is required. The storage script requires a single external USB disk with an existing ext4, NTFS or exFAT filesystem. Run from the intended non-root application account. Use `sudo docker` for host administration. This script is not yet validated on a fresh VM.

The bootstrap installs Docker Engine, Compose, Buildx, Tailscale, Git, curl, jq, Chrony, rclone and other system utilities; configures security updates, Docker log rotation, `proxynet`, and host directories. It preserves existing directory ownership and does not deploy applications or configure secrets. Use the printed PUID and PGID in application environment files. Authenticate Tailscale separately with `sudo tailscale up`. On existing hosts, package upgrades and Docker configuration changes may interrupt services; use a maintenance window. Image-managed directory permissions must be verified during deployment testing.

The storage script mounts the selected disk at `/mnt/media`, validates its UUID, configures `/etc/fstab`, and creates media, download and game synchronization directories. It never formats a disk. Verify `findmnt --mountpoint /mnt/media` before deploying media services. Saves and states live at `/mnt/media/sync/saves` and `/mnt/media/sync/states`. Do not start media services if the disk is absent. Both scripts require fresh VM testing.

For an existing Docker host or local development, use the manual steps below. Once the production bootstrap is complete, skip the network creation and repository clone steps below if already completed.

## Getting Started

### Prerequisites

- Docker 20.10+ and Docker Compose v2.20.3 or newer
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

Gluetun, qBittorrent and slskd are included in the [VPN project](docker/vpn/README.md); deploy only docker/vpn, not its three nested components independently.

For isolated local testing or manual bootstrap, a service can instead be started
with Compose. Do not start a second copy of an Arcane-managed project:

```bash
cd docker/<service-name>
cp .env.example .env
# Edit .env with your values
docker compose up -d
```

## Configuration

### Shared host environment (local development)

Copy the root `.env.example` to `.env` once per machine. Set paths to the actual host storage. Examples:

| Host | DOCKER_BASE_PATH | MEDIA_PATH |
|---|---|---|
| Windows gaming PC (WSL) | /mnt/c/DockerData | /mnt/e/Media |
| Windows laptop (WSL) | /mnt/c/DockerData | /mnt/c/Media |
| Ubuntu production | /docker | /mnt/media |

These are example paths, not migration instructions. Existing application data must be backed up and migrated before changing its bind source.

Keep application-specific settings and secrets in each project's ignored `.env`. Remove duplicate shared keys from those local files after verifying their values. Compose reads the shared file first, then the project file; exported shell variables take precedence over both. From a top-level project directory:

```bash
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

For VPN, run these commands from `docker/vpn`, not its included service directories. Included Compose files must resolve variables from the parent project; validate before deployment.

Existing project `.env.example` files remain complete standalone examples for CI and Arcane. In production, configure the same shared values in Arcane's project environment settings (and project-specific secrets separately); do not assume Arcane automatically loads the repository root file. Never commit real environment files. Do not run plain `docker compose up` after removing shared keys from local project files.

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
├── docker/                     # One directory per deployable project
│   ├── traefik/                # Reverse proxy (deploy first)
│   │   ├── config/
│   │   │   ├── traefik.yaml    # Static configuration
│   │   │   └── dynamic/        # Dynamic routing files
│   │   └── docker-compose.yml
│   └── <service>/
│       ├── docker-compose.yml
│       ├── .env.example
│       └── README.md
├── scripts/bootstrap.sh        # Production host provisioning
└── AGENTS.md                   # Repository conventions and planned CI/CD policies
```

---