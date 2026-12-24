# qbittorrent

This service is an included component of the [VPN project](../README.md). Deploy and configure it through that project, not independently. Its image and service-specific settings remain in this directory.

Access localhost:8081 or the configured Traefik hostname. Other containers use gluetun:8081. Change the temporary admin password and disable UPnP/NAT-PMP. Persistent data: DOCKER_BASE_PATH/qbittorrent/config.

## Incomplete downloads

Create `${DOCKER_BASE_PATH}/downloads/incomplete` on the internal disk before deployment, writable by PUID/PGID. In qBittorrent Downloads settings enable Keep incomplete torrents in and set `/incomplete`. Keep the default save path `/data/downloads` and existing category paths. Pause existing downloads before changing paths and verify migration with a small authorized download. Completed files are copied across filesystems before source removal; failed moves can leave data on the internal disk. Disable preallocation in qBittorrent, consider limiting active downloads to two, and monitor internal disk usage with Beszel. These settings are manual and do not impose a hard quota or automatically delete stalled downloads. Preserve the external media mount guard and VPN namespace. Exclude transient incomplete data from application backups where appropriate.
