# Maintenance instructions for Immich LXC Installers

Applies to the two maintained installers in this fork. Read this file before changing either installer. The inherited `CONTRIBUTING.md` describes upstream contribution rules, not this fork's maintenance and release policy.

## Scope and invariants

- Repository: `Tooelite/immich-lxc-installers`; integrate reviewed changes into `main`. Do not push changes to the upstream projects or blindly merge/reset to upstream.
- Native, independent Proxmox LXCs; no Docker, new application fork, new test framework or unnecessary helper layer. Inspect the actual upstream and fork code before proposing changes. Reuse Community Scripts mechanisms.
- Keep the installer and updater pointed at this fork. Preserve explicit development overrides, but never substitute Community Scripts ProxmoxVE main for the production fork. Keep unrelated inherited scripts untouched.
- The two CT scripts must use the same explicit immutable Community Scripts Core commit in `COMMUNITY_SCRIPTS_CORE_URL`, not `main`. The generated `/usr/bin/update` must use that pin for `misc/update.sh`. A changed pin is an intentional maintenance decision, never an automatic side effect of an update or upstream sync.
- Do not expose real addresses, credentials or other private test-system data in commits or public documentation.

## Periodic maintenance — both installers

Perform an individual, manual maintenance review approximately monthly to keep divergence manageable, and additionally when relevant upstream releases or fixes appear. A repository-wide commit gap alone does not establish that either installer is affected; inspect relevant changes individually before deciding what to adopt. Agents may assist with this review, but fully automated synchronization, scheduled automation and deployment are outside the current project scope. The cadence does not grant permission to deploy new Immich releases or modify live LXCs.

1. Inspect fork `main`, compare against `community-scripts/ProxmoxVE/main` and review actual relevant path changes since the last reviewed baseline. Repository-wide ahead/behind counts are indicators, not proof that either maintained installer is stale. Review upstream release notes and actual code changes; do not merge unrelated changes merely to eliminate the count.
2. Compare the pinned `community-scripts/core` commit against current upstream. Review bootstrap, host/LXC propagation, installer/update helpers, toolchain and provisioning changes. Review advancing the common Core pin as a mandatory part of every upstream maintenance cycle and whenever relevant installer or Core changes are adopted. Advance to a compatible, explicitly reviewed immutable commit, or document why the current pin is retained. Change the pin in both CT scripts and the root README together; verify both generated updaters keep or refresh the pin. Never replace it with a moving branch or introduce a separate Core fork just for version control. Record reviewed commits and outstanding tests.
3. Apply the app-specific policy below. Keep all existing fork-specific behavior. If a change is not necessary, leave it out.
4. Check the actual diff, Bash syntax of changed scripts, matching Core pins, canonical origins, and relevant existing checks. Use targeted real LXC smoke tests for affected install/update paths when available; distinguish verified source behavior from live tests. Do not invent test results. Preserve current data and config.
5. Update the app README and relevant roadmap, with upstream commits/tags or blob IDs reviewed, the changes accepted/deferred and test results. Integrate reviewed increments in main; do not publish an application-specific release tag without the applicable approval. No automatic upstream sync, forced release promotion or automatic deployment.

## Immich — patch of the existing Community LXC installer

- Sources of truth: [upstream CT](https://github.com/community-scripts/ProxmoxVE/blob/main/ct/immich.sh), [upstream install](https://github.com/community-scripts/ProxmoxVE/blob/main/install/immich-install.sh), [Immich upstream releases](https://github.com/immich-app/immich/releases).
- Follow the upstream native Community LXC installer, retaining only the necessary fork differences. Compare both upstream scripts with `ct/immich.sh` and `install/immich-install.sh`. Preserve the asset-protection patch, explicit deletion behavior, optional read-only SSHFS, fork/release checks and existing patch digest handling.
- An Immich application release is **manually approved and version-specific**. Never advance `RELEASE` simply because upstream has a newer version. Review Community installer compatibility, prepare and verify the exact `patches/immich/X.Y.Z/patch.sh` against that release, and check its protection semantics and relevant build/update paths before promotion. Keep both RELEASE declarations aligned; preserve the release gate and exact-version/no-fallback rule. Retain the existing approved version if validation or approval is missing.
- Normal `update` uses only the fork-selected Immich release and matching patch; a changed patch digest can require a rebuild even without a new release. Preserve the existing source patch checks and avoid unpatched application upgrades.
- Documentation: [Immich README](docs/immich/README.md).

## Immich Tools — standalone LXC port of the native bare-metal installer

- Sources of truth: [Community native addon](https://github.com/community-scripts/ProxmoxVE/blob/main/tools/addon/immich-power-tools.sh), [Immich Power Tools releases](https://github.com/immich-power-tools/immich-power-tools/releases), and the upstream release's build files and dependency lockfile. The Community addon is a native bare-metal installation reference, **not** an existing standalone Community LXC to patch.
- Port relevant native build/service/dependency changes into `ct/immich-tools.sh` and `install/immich-tools-install.sh`. Preserve independent LXC operation, remote Immich HTTP/PostgreSQL connection, existing credentials, non-root service, persistent `/opt/immich-tools_data` config/SQLite and staged runtime updates. Do not add a local Immich installation or create new DB roles.
- **No Immich-style application patch or release gate.** Retain the upstream release selection through Core release helpers. Review release compatibility with the deployed Immich API/schema and native build requirements during maintenance; if an incompatibility is demonstrated, report it and propose a targeted change, rather than silently adding a new release policy. New upstream application releases may be installed by normal user-invoked updates; installer/Core changes are still manually reviewed.
- Documentation: [Immich Tools README](docs/immich-tools/README.md) and [technical roadmap](ROADMAP-immich-tools.md). Keep representative integration testing minimal; no full upstream CRUD test matrix.

## Console update contract

- Both CT scripts perform the existing repository-wide GitHub fork comparison before `start`: compare Community ProxmoxVE main with this fork's main and validate `behind_by`. A successful zero count is reported. A positive count or failed/invalid response warns and requires explicit confirmation (default no, unattended stops). The check is an advisory gate for proceeding with the existing fork, not a sync or a per-application compatibility verdict.
- The generated updater pulls this fork's CT script and the pinned Core helper. Each CT update path checks the recorded script/Core origin and uses the existing Core `write_update_entrypoint` on mismatch. Preserve these checks even if no application update is available. The runtime Core website/catalog is still external; a pin fixes code, not catalog responses.
- After an intentional pin change, verify `cat /usr/bin/update` and normal update behavior in both LXCs, including the no-new-release path and cancellation by an upstream breaking-change advisory. Refresh the stored pin before the application-update decision, so a cancelled application update does not leave the entrypoint on an outdated or floating Core reference. Preserve the existing advisory and release checks; do not bypass them. The current Immich cancellation path still needs this correction (IPT-013). Existing installations still using a floating Core must invoke the fork CT script directly once, as documented in the app READMEs. Do not overwrite a running updater in place or bypass the fork/release checks.
- No live deployment is implied by a maintenance commit. Report blockers and untested behavior clearly.
