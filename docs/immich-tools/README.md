# Immich Tools LXC

Standalone native [Immich Power Tools](https://github.com/immich-power-tools/immich-power-tools) installer for Proxmox VE.

Status: RC1 in development; no verified installation command yet.

## LXC resources

| Resource | Recommended starting configuration |
| --- | --- |
| CPU | 4 vCPU |
| RAM | 6144 MiB (6 GiB) |
| Root disk | 16 GiB |
| OS | Debian 13 |
| Container | Unprivileged |

The upstream [Community Scripts addon](https://github.com/community-scripts/ProxmoxVE/blob/main/tools/addon/immich-power-tools.sh) requires at least 4096 MiB RAM for a source build. Installation and updates both build the application. Keep at least that amount available for builds; the standalone LXC defaults above are provisional until measured on a clean installation. Runtime requirements depend on usage and have not yet been measured.

[Technical roadmap](../../ROADMAP-immich-tools.md)
