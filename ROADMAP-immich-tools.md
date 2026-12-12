# Immich Tools LXC — RC1

## Scope

- Repository: Tooelite/immich-lxc-installers.
- Integration branch: `main`; merge completed increments promptly.
- Independent unprivileged LXC; no Docker; unchanged upstream Community Scripts Core pinned to a specific commit shared by both installers. Advance only through manual review and compatibility testing; see [Core maintenance](README.md#community-scripts-core-maintenance).
- Application baseline: Immich Power Tools v0.26.0; verify target Immich compatibility.
- New paths: `ct/immich-tools.sh`, `install/immich-tools-install.sh`.
- Existing Immich application build and patches remain unchanged.
- Periodic maintenance and distinct application release policies are defined in [AGENTS.md](AGENTS.md).
- No new CI, test framework or application fork; reuse existing Core/addon mechanisms. Add custom logic only for a demonstrated installer gap.

## M0 — Evidence

- [x] IPT-001 Inspect upstream Dockerfile: Bun frozen lockfile, Next.js standalone, static/public assets, migrations, native libSQL, node server.js.
  - Evidence: [v0.26.0 Dockerfile](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/Dockerfile).
- [x] IPT-002 Inspect native community addon: Node 24, build/deploy, systemd, external configuration adaptation required.
  - Evidence: [addon](https://github.com/community-scripts/ProxmoxVE/blob/main/tools/addon/immich-power-tools.sh), blob `a5cbe636014f429b3fd884f96db7ecf8385be327`.
- [x] IPT-003 Inspect existing fork: separate installer paths; repository URL explicitly configured in Immich CT script.
  - Evidence: `ct/immich.sh`, `install/immich-install.sh`.
- [x] IPT-004 Audit PostgreSQL access and application authentication.
  - Requires: IPT-001, IPT-002.
  - Done: Required SQL operations, minimum grants, auth mode and compatibility constraints identified from source.
  - Evidence: v0.26.0 (`718bdef`): reviewed indexed PostgreSQL import/call sites, API routes, workflow/import code and schema definitions. [PG pool](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/src/config/db.ts) uses DATABASE_URL or DB_*; observed PG operations are SELECT/SELECT DISTINCT/raw SELECT. [Album merge](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/src/pages/api/albums/merge.ts) and [workflow actions](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/src/lib/workflow/actionExecutor.ts) mutate Immich via API; local writes/migrations use SQLite.
  - Candidate table-level grants: CONNECT on Immich DB, USAGE on public, SELECT on asset, asset_exif, album, album_asset, album_user, person, asset_face, face_search, tag, "user"; no PG DML/DDL grants. Similar-face search requires existing vector support. Analysis only; not a new role requirement. IPT-009 reuses existing Immich credentials as in the upstream addon.
  - [Auth](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/src/handlers/serverUtils/user.utils.ts): Immich session by default, global API key optional and shared identity; SELECT 1 is checked before authenticated access. Static analysis only; runtime compatibility not proven.

## M1 — Native installer

- [x] IPT-017 Maintain LXC resource recommendation and defaults.
  - Requires: IPT-002.
  - Done: CPU/RAM/disk defaults match CT script and README; build/update RAM floor enforced; runtime figures only after measurement.
  - Evidence: `1e83046`; 2 vCPU / 4096 MiB / 12 GiB / Debian 13 match README; RAM floor from addon, CPU/disk defaults from [Vane](https://github.com/community-scripts/ProxmoxVE/blob/main/ct/vane.sh). Clean install and initial runtime verified in IPT-008; integrated workload and update resource requirements still untested.

- [x] IPT-005 Implement CT script using existing Core provisioning and release helpers.
  - Requires: IPT-002, IPT-003.
  - Done: Independent app slug, defaults, repository origin and update entrypoint.
  - Evidence: `1e83046`; Core variables derive `immich-tools-install`; standard start/build_container/description and generated update entrypoint retained.
- [x] IPT-006 Implement install script using addon build sequence and minimal dependencies.
  - Requires: IPT-005.
  - Done: Frozen lockfile, complete standalone runtime, native modules, persistent configuration/database.
  - Evidence: `1e83046`; addon build sequence retained, both Bash scripts verified with `bash -n` on 2026-12-12 (local Git blob hashes `a36b70b8b16ed0a4258cb4ccfa4d2084b807b729` and `8b56f25a7253deb3266987e19ae9fc8740d6a195`). v0.26.0 build successful in IPT-008.
- [x] IPT-007 Configure non-root systemd service and external Immich connection.
  - Requires: IPT-004, IPT-006.
  - Done: No local Immich/DB prerequisite; secrets protected; network configuration explicit.
  - Evidence: `1e83046`; independent systemd service, persistent environment file and SQLite path; remote parameters supplied after install.
- [x] IPT-008 Verify clean LXC install.
  - Requires: IPT-007.
  - Done: Shell syntax valid; build, service startup and HTTP healthcheck successful with recommended resources.
  - Evidence: 2026-12-12 user-run clean unprivileged Debian 13 LXC on PVE 9.3.1, 2 vCPU / 4096 MiB / 12 GiB; v0.26.0, Node 24.24.0, Bun 1.4.5, Next.js 15.5.28. Installer completed; systemd enabled and active, ready in 326 ms, `/api/health` returned healthy, no errors in initial service journal. Idle snapshot: 125 MiB LXC RAM used, service 102.9 MiB (411.9 MiB service peak), zero swap used; root filesystem 1.4 GiB used (12%). Build peak not measured. Subsequent Immich integration and update/restart evidence is tracked in IPT-009, IPT-010 and IPT-012. Verbose output sometimes joins status text and command output, also in Core; non-blocking upstream build/OS notices.

## M2 — Integration

- [x] IPT-009 Configure PostgreSQL connectivity to existing Immich.
  - Requires: IPT-004, IPT-008.
  - Done: Remote PostgreSQL access works using the existing Immich credentials, following the upstream addon. No new role or grants required; no automatic changes to Immich LXC.
  - Evidence: 2026-12-12 user-run login and Manage Albums view successfully displayed a test album with thumbnail and size. The [album list handler](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/src/pages/api/albums/list.ts) queries PostgreSQL directly. Existing credentials reused; network access configured manually.
- [x] IPT-010 Verify API login and representative read/write operations on test data.
  - Requires: IPT-009.
  - Done: Immich login, SQL-backed view and one reversible API edit succeed.
  - Evidence: 2026-12-12 user confirmed login, SQL-backed Manage Albums and successful test-image deletion through Immich Power Tools, verification and restoration in Immich. Find Assets AI parsing is optional and was not needed for this test.

## M3 — Update

- [x] IPT-011 Implement native update using Core release helpers.
  - Requires: IPT-006, IPT-007.
  - Done: Rebuild/activate release, preserve config and SQLite; failed build does not destroy working runtime.
  - Evidence: `1e83046`; existing Core release helpers with staging target; active service stopped only after successful build, previous runtime retained. Live update/recovery pending IPT-012.
- [ ] IPT-012 Verify restart, update and recovery.
  - Requires: IPT-010, IPT-011.
  - Done: Service survives restart; update retains data; previous working state recoverable.
  - Partial: 2026-12-12 user-run direct fork CT update invocation completed with `No update available: immich-tools (0.26.0)` and `Cleaned`. No-release update path passed; subsequent normal console `update` also succeeded according to user confirmation. Actual release replacement and recovery remain untested. The designated latest stable release was still v0.26.0 on 2026-12-12 ([upstream release](https://github.com/immich-power-tools/immich-power-tools/releases/tag/v0.26.0)); no artificial release or forced reinstall is required to exercise the already verified no-release path. Source review confirms staging, Core pending marker, and retained previous runtime, but not a full rollback after SQLite or shared runtime changes. The README requires a pre-update Proxmox backup. Completion requires actual upgrade/recovery evidence or explicit maintainer approval to defer those tests beyond RC1.

## RC1

- [x] IPT-016 Separate application READMEs and root installer index.
  - Evidence: `72213c4`, `2fa627c`, `d96ca5c`, `6deb6b5`. Existing Immich documentation moved; upstream linked.

- [x] IPT-013 Verify installer and updater repository origin.
  - Requires: IPT-003.
  - Done: Canonical installer and update URLs verified, both installers use the same deliberately maintained Core pin, generated updaters retain/refresh it, and both perform the fork freshness check before installation/update; a cancelled application update must not leave the stored Core pin stale or floating; no broken references.
  - Evidence: Canonical Immich origin implemented in `48df7a1`; Immich Tools origin implemented in `1e83046`. Clean install log and user-provided Tools `/usr/bin/update` confirm the fork URL. Reviewed Core `misc/update.sh` (blob `2398726e7d476a737ec9ac233ef1464a1d1caf00`): script lookup and download both use the exported `COMMUNITY_SCRIPTS_URL`; the generated fallback uses the same URL. Shared Core and upstream application releases remain intentional dependencies. 2026-12-12 user-provided Tools `/usr/bin/update` after direct fork CT invocation confirms canonical fork URL, pinned Core URL, correct app slug/name and fork fallback, despite no new application release. Subsequent normal console `update` succeeded according to user confirmation; the initial Immich cancellation at the PR #18605 advisory left the stored Core URL floating. Commit `8795b77` moved the existing Core generator call before the fork and application-update decisions in both CT scripts; the user confirmed successful Immich retest on 2026-12-12 and approved closure of IPT-013. The revised shared block is identical in both CT scripts; application-specific release checks and Community advisories remain intact. Tools live verification was performed before this ordering correction, and the post-correction Tools cancellation path was not independently exercised. Detailed fork guard output and a full local script syntax check were not supplied; actual release replacement/recovery remain IPT-012.
- [ ] IPT-014 Review RC1 installer diff and install command.
  - Requires: IPT-008, IPT-010, IPT-012, IPT-013, IPT-016, IPT-017.
  - Done: Existing Immich build and patches unchanged; main-origin installer/update verified; minimal usage instructions.
  - Review (2026-12-12): compared `933f4d9` to `e46cd6c`; only the two maintained CT scripts, the new Tools install script, and documentation changed. Existing Immich install script and patch files are unchanged. Identified and corrected a Tools release-check error path that previously exited successfully on a technical error; use the existing Core return-code contract (1 = no update, other nonzero = error). Both full Tools scripts passed local `bash -n` with Git blob hashes matching the reviewed candidate (`eb741168876448f453d45d9380aaaa20d68e5c19` and `8b56f25a7253deb3266987e19ae9fc8740d6a195`). Isolated tests of the changed update function with stubbed release check returned 0 for Core rc=1 and preserved rc=6,22,250 for errors. These were not live release/build tests. Static review complete; closure awaits IPT-012 or explicit approval of the remaining test limitation.
- [ ] IPT-015 Release RC1 after approval.
  - Requires: IPT-014.
  - Done: All RC1 changes integrated into main; application-specific release tag `immich-tools-v0.1.0-rc1`.

## Optional — Reverse proxy (not an RC1 release blocker)

- [ ] IPT-018 Document and verify an optional Caddy HTTPS reverse-proxy example for Immich and Immich Tools.
  - After: IPT-009 and IPT-010 (working direct connections).
  - Done: Both applications reachable via separate HTTPS hostnames using an existing local TLS certificate; application URL and cookie settings verified where required; anonymized example in the Immich Tools README.
  - Scope: Optional manual configuration only; no Caddy dependency or changes to the installers. Certificate details, DNS and Caddy placement to be determined when this task is started.

## Blockers

- IPT-012: Actual application upgrade/recovery untested because no newer stable release is available. Service restart, normal no-release update, installation and representative integration passed. Maintainer approval is needed to defer the remaining upgrade/recovery test beyond RC1.

## Tracking

- Mark complete only after the stated acceptance criterion is met; add commit SHA or concise verification result. Review each installer change against existing Core/addon mechanisms; remove unnecessary deviations.
- Update blockers in place. Next task = maintainer decision on the IPT-012 test limitation; then close the final review and consider RC1 release approval.
- Integrate completed increments into main; remove merged feature branches. No RC1 tag until IPT-015.
