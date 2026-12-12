# Immich LXC Installers

Native Proxmox VE installers based on [Community Scripts](https://github.com/community-scripts/ProxmoxVE). Each application runs in its own LXC without Docker.

| Installer | Documentation |
| --- | --- |
| Immich — asset protection and optional read-only SSHFS | [Immich](docs/immich/README.md) |
| Immich Tools — standalone Immich Power Tools (in development) | [Immich Tools](docs/immich-tools/README.md) |

## Community Scripts Core maintenance

Both installers and their updaters use the same pinned upstream [Core commit `12d3081e`](https://github.com/community-scripts/core/commit/12d3081e45f10ab2cf0d257d16c3e1c6ec0d3854). The pin is updated only when relevant changes justify it. Community advisories remain active.

Maintenance policy: [AGENTS.md](AGENTS.md).

[Upstream documentation](https://github.com/community-scripts/ProxmoxVE#readme) · [Community Scripts Core](https://github.com/community-scripts/core) · [MIT License](LICENSE)
