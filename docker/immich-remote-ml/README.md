# Immich Remote Machine Learning (Windows RTX)

Optional CUDA-backed Immich machine-learning worker for the Windows gaming PC.
The G3 remains the production Immich server, database, photo store and local ML
fallback. This project is **not** an Arcane project and must not be deployed on
the G3. Run it manually from a Windows checkout using Docker Desktop.

## Design

- Immich ML image is pinned to `v4.0.1-cuda`, matching the production Immich
  server and local ML version. Update both together in one reviewed change.
- NVIDIA CUDA acceleration uses Immich's upstream Compose device reservation.
  No custom ML image, scripts, database, photo mount or application secrets.
- The model cache is a Docker named volume on the Windows Docker Desktop disk.
  It is rebuildable and does not need backup.
- Port 3003 is published for the G3 to reach the worker. The ML API has no
  authentication. Never expose this port to the public internet.

The Windows host must have Docker Desktop using its WSL2 backend, a supported
NVIDIA driver, and Docker GPU passthrough. The CUDA container test documented
during onboarding succeeded on the RTX 3060. That proves Docker GPU access,
not yet that the Immich ML image itself has completed an inference.

## Start on Windows

From PowerShell in a checkout of this repository:

```powershell
cd docker\immich-remote-ml
docker compose --env-file .env.example config --quiet
docker compose --env-file .env.example up -d
docker compose ps
docker logs --tail 80 immich-remote-ml
```

The first start downloads the pinned image and ML models as needed. Keep Docker
Desktop and the gaming PC running while GPU processing is desired. If the PC is
off or asleep, Immich uses its local G3 ML URL as fallback.

Verify that the worker is responding locally before connecting Immich:

```powershell
Invoke-WebRequest http://localhost:3003/ping
```

Then inspect the worker logs and verify the CUDA provider is available during
a real ML task. A successful `nvidia-smi` in a generic CUDA image alone does
not prove that Immich's ONNX Runtime is using CUDA.

## Network security and reachability

The ML endpoint has no authentication and receives image previews from Immich.
Use only the existing private Tailscale network. Do not add a router port
forward, Traefik route, public DNS record, or Tailscale Funnel.

Docker Desktop publishes port 3003 on the Windows host. Restrict inbound TCP
3003 with Windows Defender Firewall to the G3's Tailscale IP, and ensure the
tailnet ACL permits only the G3 to reach the Windows worker on TCP 3003. For
example, run PowerShell as Administrator after replacing the placeholder:

```powershell
$G3TailscaleIP = "<G3-Tailscale-IP>"
New-NetFirewallRule -DisplayName "Immich Remote ML from G3" -Direction Inbound -Action Allow -Protocol TCP -LocalPort 3003 -RemoteAddress $G3TailscaleIP -Profile Any
```

Review existing Windows firewall rules and remove/disable any broader inbound
allow rule for TCP 3003; a narrow allow rule does not override a separate broad
allow rule. Confirm the Windows Tailscale address and tailnet ACL before use.

**Important routing preflight:** the G3 host's Tailscale connection does not
automatically guarantee that a Docker bridge container can reach a Tailscale
peer. Before adding the worker URL in Immich, test the endpoint from the
running Immich server container (replace the address):

```bash
docker exec immich node -e 'fetch("http://<WINDOWS-TAILSCALE-IP>:3003/ping").then(async r => { console.log(r.status, await r.text()); process.exit(r.ok ? 0 : 1); }).catch(e => { console.error(e); process.exit(1); })'
```

If this test fails, do not expose the ML port more broadly or add a public
route. Stop and solve the private container-to-tailnet routing deliberately
before enabling the remote URL. Do not assume host-to-host Tailscale ping
proves container-to-host reachability.

## Connect to Immich

After the G3-container reachability test succeeds:

1. Open Immich Administration > Settings > Machine Learning.
2. Keep the built-in `http://immich-machine-learning:3003` URL.
3. Add `http://<WINDOWS-TAILSCALE-IP>:3003` as another URL.
4. Put the Windows URL before the built-in URL so CUDA is tried first and the
   G3 CPU worker remains the fallback.
5. Save and run a small Smart Search or Face Detection test. Confirm worker
   activity in the Windows container logs and GPU utilization with
   `nvidia-smi`.

Immich tries configured URLs sequentially, not as a load balancer. An
unavailable remote worker is temporarily skipped and the local URL can process
the task. Smart Search and Face Detection inference (including face embeddings)
can run remotely; final facial-recognition clustering remains on the G3
server/database. Image previews are sent to the remote worker for processing.

## Maintenance

- Keep this image version synchronized with the production Immich server and
  G3 ML image. Review upgrades together; do not let the Windows worker run a
  different Immich release.
- The model cache is disposable. Recreating it causes model downloads again.
- To stop the optional worker: `docker compose down`. This does not affect
  G3 Immich; its built-in ML URL remains available.
- No photos, database, or persistent application library are stored on this
  Windows worker.
