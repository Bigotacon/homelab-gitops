# qbittorrent

This service is an included component of the [VPN project](../vpn/README.md). Deploy and configure it through that project, not independently. Its image and service-specific settings remain in this directory.

Access localhost:8081 or the configured Traefik hostname. Other containers use gluetun:8081. Change the temporary admin password and disable UPnP/NAT-PMP. Persistent data: DOCKER_BASE_PATH/qbittorrent/config.
