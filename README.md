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

**Manual maintenance:** review advancing the common Core pin during each monthly maintenance review and whenever relevant upstream changes are adopted. Assess the actual impact on each installer. Advance the pin only if relevant upstream changes or compatibility requirements justify it and the candidate commit is compatible with both installers. Update both CT scripts and this documentation together; otherwise retain the existing pin and record the review outcome. A newer commit alone is not a reason to advance. Validate installation and update behavior before considering the new pin tested. Do not automatically follow Core `main`.

New installations record the pinned Core URL in `/usr/bin/update`. When invoked in an existing application LXC, the fork CT script checks and refreshes the generated entrypoint before the fork and application-update decisions, including the Community breaking-change advisory. It corrects a stale Core URL, script origin, application slug/name or missing helper reference even when no new application release is installed or the application update is cancelled. It does not change the updater on the Proxmox host. For existing containers whose entrypoint still loads Core `main`, run the fork's CT script directly once inside the appropriate LXC (see the application README); this avoids executing the old unpinned helper. The first pinned Core snapshot was selected by source review. The Tools LXC successfully refreshed its pin and ran the normal console update. The original Immich cancellation path exposed an ordering bug; both CT scripts now refresh the entrypoint before the update decisions while keeping the existing advisory and release checks. The user confirmed the corrected Immich updater refresh on 2026-12-12; the Tools updater pin and normal console update had already been verified. See IPT-013 for the verification scope.

Core pinning freezes the referenced Core code, not the Community website/catalog responses, operating-system packages, application releases or other external dependencies. Immich's existing release/patch gate and Immich Tools' upstream release policy are unchanged.

[Upstream documentation](https://github.com/community-scripts/ProxmoxVE#readme) · [Community Scripts Core](https://github.com/community-scripts/core) · [MIT License](LICENSE)
