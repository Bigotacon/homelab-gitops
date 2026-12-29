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

### 4. Prepare the G3 host

Run both scripts from your regular Ubuntu 26.04 LTS application account with `sudo`.
Leave the media drive disconnected for the first step. On an existing host, use a maintenance
window. Package upgrades and Docker configuration changes can interrupt services.

```bash
sudo apt update
sudo apt install -y git ca-certificates
git clone --branch main https://github.com/Bigotacon/homelab-gitops.git
cd homelab-gitops
sudo bash scripts/bootstrap.sh
```

Wait for `BOOTSTRAP COMPLETE`. Check the reported PUID, PGID and any reboot notice.
The script installs Docker Engine, Compose, Buildx, Tailscale, Chrony, rclone and host tools.
It prepares `proxynet`, security updates, log rotation, backup locations and application
directories under `/docker`. Existing directory owners are preserved. Review permission
errors on the named directories only. Seerr uses UID/GID `1000:1000` independently of
the host account. The default Uptime Kuma data path is `/docker/uptime-kuma`.

Use `sudo docker` for host administration and `sudo tailscale up` to sign in.
The optional Intel check reports the render node and group ID. Verify device mapping
and a real Jellyfin transcode separately. Bootstrap does not deploy apps or write secrets.

### 5. Prepare and verify external media

Back up irreplaceable files first. Remove the installer USB and connect only the
intended media disk. Check its model, size, filesystem and UUID before proceeding.

```bash
lsblk -o NAME,MODEL,SIZE,TRAN,FSTYPE,UUID,MOUNTPOINTS
sudo bash scripts/setup-storage.sh
findmnt --mountpoint /mnt/media -o SOURCE,UUID,FSTYPE,OPTIONS
```

The script accepts one USB disk with one existing supported filesystem (ext4,
NTFS via ntfs3, or exFAT). It never formats the disk. The mount point is always
`/mnt/media`. **Use the exact printed `MEDIA_PATH` in the host environment and
each Arcane project.** A project-specific `.env` can override the shared value.

| Existing layout | Example `MEDIA_PATH` |
|---|---|
| Blank filesystem or libraries at the disk root | `/mnt/media` |
| Libraries under Windows `E:\Media` | `/mnt/media/Media` |

An existing `Media` directory keeps its spelling. Mixed root and nested libraries,
multiple candidates, symlinks and conflicting fstab entries stop setup for review.
Resolve ambiguity from a backup-aware inventory before rerunning. No files are moved.
The script prepares `downloads/aurral`, `downloads/metube`, `sync/retroarch/saves`, `sync/retroarch/states`,
`sync/dolphin/GC`, legacy `sync/saves`, `sync/states` and the other
service directories beneath the chosen path. Save the reported UUID for verification.

A failed setup attempts to unmount only the mount it created. Directories already
created on the disk are preserved. An existing mount with different options requires
manual review. Logs are private under `/var/log/picaro-house/`.

### 6. Verify restart and recovery

- On an existing install, rerun storage setup in a maintenance window. It backs up
  `/etc/fstab` before adding or upgrading its own marked entry. Recreate affected
  containers through their existing manager so the new bind settings take effect.
  Keep the VPN project together. Verify backups before enabling two-way save sync.
- At boot, systemd orders the USB mount attempt before Docker. If the disk is
  missing, the device wait expires after 10 seconds and independent services can
  start. Every media bind has `create_host_path: false`. Keep the underlying SSD
  mount point empty. An existing directory alone cannot prove the correct drive is mounted.
- Before first deployment, reboot once with the drive connected. Compare the
  mounted UUID, options and actual library contents with the intended disk.
  Test missing-drive behavior with disposable data before trusting unattended recovery.
- If the disk is missing or arrives late, keep media projects stopped. Inspect
  `/mnt/media` for unexpected local files while unmounted. Reconnect the intended
  disk, rerun `sudo bash scripts/setup-storage.sh`, verify the UUID and path, then
  redeploy the affected projects through Arcane. Never create fallback folders on the SSD.
- On Windows/WSL, create the required folders on the intended media drive before
  deploying a project. The Linux host scripts are for Ubuntu Server.

GitHub Actions checks syntax, ShellCheck and rendered Compose mounts. Verify live
package installation, physical USB storage and power recovery on the G3.

For an existing Docker host or local development, use the manual steps below.
After production bootstrap, skip network creation and cloning if already completed.

## IT-Tools

[IT-Tools](docker/it-tools/) provides browser-based developer utilities through Traefik HTTPS on trusted networks.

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
cd homelab-gitops
umask 077
test -e .env || cp .env.example .env
# Set shared host values in .env, including the verified MEDIA_PATH.
cd docker/traefik
test -e .env || cp .env.example .env
# Set DUCKDNS_TOKEN locally and check any shared overrides.
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

Verify Traefik is healthy and check its logs for routing and certificate errors. The dashboard is disabled.

### 3. Deploy other services

Bootstrap [Arcane](docker/arcane/) independently, then configure Git Sync to follow main on the production G3. Configure environment variables and secrets in Arcane outside Git. Develop on short-lived feature branches locally and merge reviewed PRs into main.

Gluetun, qBittorrent and slskd are included in the [VPN project](docker/vpn/README.md); deploy only docker/vpn, not its three nested components independently.

For isolated local testing or manual bootstrap, a service can instead be started
with Compose. Do not start a second copy of an Arcane-managed project:

```bash
cd docker/<service-name>
umask 077
test -e .env || cp .env.example .env
# Edit .env with your values and check shared overrides.
docker compose --env-file ../../.env --env-file .env config --quiet
docker compose --env-file ../../.env --env-file .env up -d
```

## MeTube

[MeTube](docker/metube/) provides authenticated, always-on downloads of authorized media through Traefik HTTPS. It keeps its state on application storage and downloaded files on the media drive.

## Networking Toolbox

[Networking Toolbox](docker/networking-toolbox/) provides DNS, TLS and subnet diagnostics through Traefik HTTPS on trusted networks.

## Configuration

### Shared host environment (local development)

Copy the root `.env.example` to `.env` once per machine. Set paths to the actual host storage. Examples:

| Host | DOCKER_BASE_PATH | MEDIA_PATH |
|---|---|---|
| Windows gaming PC (WSL) | /mnt/c/DockerData | /mnt/e/Media |
| Windows laptop (WSL) | /mnt/c/DockerData | /mnt/c/Media |
| Ubuntu production | /docker | Use the printed `MEDIA_PATH`, e.g. `/mnt/media` or `/mnt/media/Media` |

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
| `HOST_LAN_IP` | Per-host reserved private IPv4 for LAN-bound services; loopback for local setup | `127.0.0.1` |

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
├── scripts/setup-storage.sh    # External media mount and directory checks
└── AGENTS.md                   # Repository conventions and planned CI/CD policies
```

---
