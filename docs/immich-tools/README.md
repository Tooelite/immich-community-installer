# Immich Tools LXC

Standalone native [Immich Power Tools](https://github.com/immich-power-tools/immich-power-tools) installer for Proxmox VE.

Status: RC1 in development; no verified installation command yet.

## LXC resources

| Resource | Recommended starting configuration |
| --- | --- |
| CPU | 2 vCPU |
| RAM | 4096 MiB (4 GiB) |
| Root disk | 12 GiB |
| OS | Debian 13 |
| Container | Unprivileged |

The upstream [Community Scripts addon](https://github.com/community-scripts/ProxmoxVE/blob/main/tools/addon/immich-power-tools.sh) requires at least 4096 MiB RAM for a source build. Installation and updates both build the application. CPU and disk defaults follow the comparable [Vane standalone Next.js installer](https://github.com/community-scripts/ProxmoxVE/blob/main/ct/vane.sh). These are starting defaults, not measured minimum requirements. Keep 4096 MiB RAM configured for builds and updates.

[Technical roadmap](../../ROADMAP-immich-tools.md)
