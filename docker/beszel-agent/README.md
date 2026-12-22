# Beszel Agent

Optional independent project. Do not deploy or configure Arcane Git Sync until enrolled in the hub. Copy `.env.example` to `.env` and replace the key and token with actual enrollment values.

Deploy through Arcane Git Sync from main, selecting the target environment and keeping its .env private. For the G3 retain the default local Unix socket and loopback hub URL. For the Pi set BESZEL_DISABLE_SSH=true and BESZEL_HUB_URL to the reachable HTTPS Hub URL; use a distinct system enrollment token. The remote agent initiates WebSocket connections and does not need an inbound listener. See [Beszel environment variables](https://beszel.dev/guide/environment-variables). Verify healthy status and metrics in the Hub after deployment. ARM64 image pull and native health command invocation were verified; live enrollment and WebSocket-only operation remain untested.

When migrating from the combined project, stop and remove the old agent container without deleting its bind-mounted data. Do not deploy the standalone project until ready.
