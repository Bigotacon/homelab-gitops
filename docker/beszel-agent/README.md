# Beszel Agent

Optional independent project. Do not deploy or configure Arcane Git Sync until enrolled in the hub. Copy `.env.example` to `.env` and replace the key and token with actual enrollment values.

The preserved configuration uses a shared local Unix socket and Linux host networking. It is a same-host template, not a ready-to-deploy Raspberry Pi configuration. Before deploying on a separate host, adapt the listener, hub URL and network access using the [Beszel documentation](https://beszel.dev/guide/getting-started). Verify metrics in the hub after deployment.

When migrating from the combined project, stop and remove the old agent container without deleting its bind-mounted data. Do not deploy the standalone project until ready.
