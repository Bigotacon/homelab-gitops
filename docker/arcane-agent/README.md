# Arcane Agent

Connect a remote Docker host (initially the Raspberry Pi) to the existing Arcane Manager. The agent initiates an outbound tunnel; no inbound port, Traefik route or proxynet is required. There is no separate development UI. Use the Manager UI (for example https://arcane.example.com).

## Prerequisites

- Docker Engine and Compose on the agent host.
- Reachable Manager with compatible version and valid TLS.
- Create an agent in the Manager and securely save its single-use enrollment token in a private host file. Never commit the token or print it in diagnostics.
- Copy .env.example to .env if absent and set ARCANE_AGENT_TOKEN_PATH to the existing private token file. Ensure the container can read it without making it publicly readable.
- The Docker socket grants powerful host access; only deploy on trusted hosts.

## Bootstrap after approval

From this directory, run:

```sh
docker compose --env-file .env config --quiet
docker compose --env-file .env up -d
docker compose ps
```

Check that the agent appears Online in the Manager and that remote Docker inventory is visible. The enrollment token embeds the Manager URL; if it is unreachable, correct the Manager enrollment configuration and generate a new token. Do not disable TLS verification.

The named arcane-agent-data volume persists agent identity and credentials at /app/data. Preserve it across upgrades and protect backups. Do not remove the volume during rollback. To stop the bootstrap project use docker compose --env-file .env stop. Avoid self-redeployment of the agent through its own connection; perform coordinated manual upgrades from reviewed Git changes.

## Validation

The original Compose syntax, token existence, v3.3.1 image pull and linux/arm64 image inspection passed on the Pi. The repository variant parameterizes the token path and pins the reported pull digest; CI and actual enrollment must still be verified. No production deployment is authorized by this PR.

Upstream: https://getarcane.app/docs/remote/agents and https://getarcane.app/docs/reference/environment-variables

The native health command and timeout flag were verified on the Pi with v3.3.1 using an isolated container. Docker health checks detect local Agent responsiveness, not Manager connectivity, and do not themselves restart unhealthy containers. Verify actual healthy status and Manager connectivity after approved deployment.

The Agent explicitly uses WebSocket transport to avoid gRPC registration timeouts behind the existing Traefik configuration. Preserve the named data volume when recreating the container.
