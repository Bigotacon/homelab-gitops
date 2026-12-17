# gluetun

This service is an included component of the [VPN project](../vpn/README.md). Deploy and configure it through that project, not independently. Its image and service-specific settings remain in this directory.

AirVPN WireGuard, Traefik routes, loopback UI ports and VPN firewall are configured here. Optional country/city filters select eligible servers. Persistent data: DOCKER_BASE_PATH/gluetun.
