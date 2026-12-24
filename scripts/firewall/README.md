# Host deployment safeguards

Run on the target Linux host, against its local Docker daemon, before stopping or recreating containers. Use the actual Arcane Compose project name and effective environment files. Do not export secrets to Git.

Example (Pi, adjust env file paths to actual protected recovery files):

```sh
python3 ~/homelab-gitops/scripts/preflight-ports.py --project traefik-ops --file /app/data/projects/traefik-ops/docker-compose.yml --env-file ~/homelab-gitops/docker/traefik/.env
```

The check is read-only, detects overlapping published ports and native listeners, and fails closed on unsupported dynamic/range ports or host networking. Exact existing bindings owned by the same service/project are allowed. It is a point-in-time check, not a reservation. Arcane UI deployments do not automatically invoke it; use it as a manual gate until a supported native hook is verified. It does not inspect unpublished host-network ports or guarantee race-free deployment.

## G3 firewall persistence

Preserves the existing IPv4 DOCKER-USER policy: only the Pi may access G3 LAN TCP 3552 and 8080 through Docker forwarding. Loopback SSH recovery is unchanged. No flush or default-policy change. Existing unrelated rules are preserved. Requires Docker iptables backend.

On homelab-prod only, after reviewing existing rules and keeping SSH access open:

```sh
cd ~/homelab-gitops/scripts/firewall
sudo install -m 0755 homelab-firewall.sh /usr/local/sbin/homelab-firewall
sudo install -m 0644 homelab-firewall.service /etc/systemd/system/homelab-firewall.service
sudo test -e /etc/homelab-firewall.env || sudo install -m 0600 homelab-firewall.env.example /etc/homelab-firewall.env
sudoedit /etc/homelab-firewall.env
sudo systemctl daemon-reload
sudo systemctl enable homelab-firewall.service
sudo systemctl restart homelab-firewall.service
sudo systemctl status homelab-firewall.service
sudo iptables -S DOCKER-USER
```

Confirm Pi can reach manager and ping endpoint, another LAN device cannot, and SSH tunnel still works. Verify after a scheduled Docker restart/reboot. The service runs after Docker, so a startup exposure window remains possible; rule ordering and other firewall chains must be audited. This is not a general firewall or IPv6 policy. Do not forward these ports on the router. Do not install on Pi. Rollback: restore the previous local script/unit from a protected backup; disabling the unit does not remove installed rules. Review and back up existing files before installation.
