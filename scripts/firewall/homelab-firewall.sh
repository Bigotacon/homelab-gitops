#!/usr/bin/env bash
set -Eeuo pipefail
[[ $(hostname -s) == homelab-prod ]] || { echo "Wrong host" >&2; exit 1; }
[[ $EUID == 0 ]] || { echo "Run as root" >&2; exit 1; }
: "${HOST_LAN_IP:?Set HOST_LAN_IP}"
: "${MONITOR_LAN_IP:?Set MONITOR_LAN_IP}"
python3 - "$HOST_LAN_IP" "$MONITOR_LAN_IP" <<'PY'
import ipaddress, sys
a,b = map(ipaddress.IPv4Address, sys.argv[1:])
assert a.is_private and b.is_private and a != b and not a.is_loopback and not b.is_loopback
PY
iptables -w -S DOCKER-USER >/dev/null
iptables -w -C FORWARD -j DOCKER-USER
for port in 3552 8080; do
    rule=( ! -s "$MONITOR_LAN_IP/32" -p tcp -m conntrack --ctorigdst "$HOST_LAN_IP" --ctorigdstport "$port" --ctdir ORIGINAL -j DROP )
    if ! iptables -w -C DOCKER-USER "${rule[@]}" 2>/dev/null; then
        iptables -w -I DOCKER-USER 1 "${rule[@]}"
    fi
    iptables -w -C DOCKER-USER "${rule[@]}"
done
echo "PASS: management firewall rules present"
