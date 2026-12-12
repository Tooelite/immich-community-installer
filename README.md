# Immich LXC Installers

Native Proxmox VE installers based on [Community Scripts](https://github.com/community-scripts/ProxmoxVE). Each application runs in its own LXC without Docker.

| Installer | Documentation |
| --- | --- |
| Immich — asset protection and optional read-only SSHFS | [Immich](docs/immich/README.md) |
| Immich Tools — standalone Immich Power Tools (in development) | [Immich Tools](docs/immich-tools/README.md) |

## Maintenance

[AGENTS.md](AGENTS.md) defines the periodic maintenance process for humans and agents, including separate update policies for the patched Immich Community LXC and the standalone Immich Tools native installer port.

## Community Scripts Core maintenance

Both installers use the same fixed upstream [Core commit `12d3081e45f10ab2cf0d257d16c3e1c6ec0d3854`](https://github.com/community-scripts/core/commit/12d3081e45f10ab2cf0d257d16c3e1c6ec0d3854), including the generated updater's `misc/update.sh`. This is a precaution against unreviewed changes to the installer and update engine, not a separate Core fork. The installer scripts continue to come from this repository.

**Manual maintenance:** review advancing the common Core pin during each monthly maintenance review and whenever relevant upstream changes are adopted. Select a compatible, explicitly reviewed commit and deliberately update the pinned URL in both CT scripts and this documentation together, or record why the existing pin is retained. Validate installation and update behavior before considering the new pin tested. Do not automatically follow Core `main`.

New installations record the pinned Core URL in `/usr/bin/update`. On a normal application update invocation, the fork CT script refreshes that entrypoint if its recorded Core URL or script origin differs, even when no new application release is installed. For existing containers whose entrypoint still loads Core `main`, run the fork's CT script directly once inside the appropriate LXC (see the application README); this avoids executing the old unpinned helper. The first pinned Core snapshot was selected by source review. The Tools LXC successfully refreshed its pin and ran the normal console update. In the existing Immich LXC, cancelling a Community breaking-change advisory prevented the entrypoint refresh; correcting this ordering without bypassing the advisory remains open in IPT-013.

Core pinning freezes the referenced Core code, not the Community website/catalog responses, operating-system packages, application releases or other external dependencies. Immich's existing release/patch gate and Immich Tools' upstream release policy are unchanged.

[Upstream documentation](https://github.com/community-scripts/ProxmoxVE#readme) · [Community Scripts Core](https://github.com/community-scripts/core) · [MIT License](LICENSE)
