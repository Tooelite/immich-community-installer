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
  - Evidence: `1e83046`; native addon build sequence retained. v0.26.0 built successfully (IPT-008).
- [x] IPT-007 Configure non-root systemd service and external Immich connection.
  - Requires: IPT-004, IPT-006.
  - Done: No local Immich/DB prerequisite; secrets protected; network configuration explicit.
  - Evidence: `1e83046`; independent systemd service, persistent environment file and SQLite path; remote parameters supplied after install.
- [x] IPT-008 Verify clean LXC install.
  - Requires: IPT-007.
  - Done: Shell syntax valid; build, service startup and HTTP healthcheck successful with recommended resources.
  - Evidence: Clean unprivileged Debian 13 LXC installation on PVE 9.3.1 with 2 vCPU / 4096 MiB / 12 GiB; v0.26.0, Node 24, Bun 1.4 and Next.js 15. Service enabled and active; HTTP health check passed. Initial idle resource measurements are summarized in the application README.

## M2 — Integration

- [x] IPT-009 Configure PostgreSQL connectivity to existing Immich.
  - Requires: IPT-004, IPT-008.
  - Done: Remote PostgreSQL access works using the existing Immich credentials, following the upstream addon. No new role or grants required; no automatic changes to Immich LXC.
  - Evidence: Immich login and SQL-backed Manage Albums view verified. The [album list handler](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/src/pages/api/albums/list.ts) queries PostgreSQL directly. Existing credentials reused; network access configured separately.
- [x] IPT-010 Verify API login and representative read/write operations on test data.
  - Requires: IPT-009.
  - Done: Immich login, SQL-backed view and one reversible API edit succeed.
  - Evidence: Immich login, SQL-backed album view and reversible image deletion/restoration verified.

## M3 — Update

- [x] IPT-011 Implement native update using Core release helpers.
  - Requires: IPT-006, IPT-007.
  - Done: Rebuild/activate release, preserve config and SQLite; failed build does not destroy working runtime.
  - Evidence: `1e83046`; existing Core release helpers with staging target; active service stopped only after successful build, previous runtime retained. Live update/recovery pending IPT-012.
- [ ] IPT-012 Verify restart, update and recovery.
  - Requires: IPT-010, IPT-011.
  - Done: Service survives restart; update retains data; previous working state recoverable.
  - Partial: Service restart and console update without a newer release verified. Actual application-version upgrade and backup restoration remain untested. Latest stable release at review: [v0.26.0](https://github.com/immich-power-tools/immich-power-tools/releases/tag/v0.26.0). Source review confirms staged runtime replacement and previous-runtime retention; a pre-update LXC backup is recommended for full recovery.

## RC1

- [x] IPT-016 Separate application READMEs and root installer index.
  - Evidence: `72213c4`, `2fa627c`, `d96ca5c`, `6deb6b5`. Existing Immich documentation moved; upstream linked.

- [x] IPT-013 Verify installer and updater repository origin.
  - Requires: IPT-003.
  - Done: Canonical installer and update URLs verified, both installers use the same deliberately maintained Core pin, generated updaters retain/refresh it, and both perform the fork freshness check before installation/update; a cancelled application update must not leave the stored Core pin stale or floating; no broken references.
  - Evidence: `48df7a1`, `1e83046`, `783edbf`, `8795b77`. Both installers use the same pinned Core and fork origin. Tools updater refresh and normal console update verified; Immich pin refresh after cancellation at the Community breaking-change advisory verified. The shared early refresh block is identical in both CT scripts; the corresponding Tools cancellation path was not tested separately. Application release gates and Community advisories remain intact.
- [ ] IPT-014 Review RC1 installer diff and install command.
  - Requires: IPT-008, IPT-010, IPT-012, IPT-013, IPT-016, IPT-017.
  - Done: Existing Immich build and patches unchanged; main-origin installer/update verified; minimal usage instructions.
  - Review: compared `933f4d9` to `e46cd6c`; existing Immich install script and patch files unchanged. Tools release-check error propagation corrected in `b14d6e4` using the existing Core return-code contract (1 = no update, other nonzero = error). Static source review completed. Full current-script syntax and release-check failure-path tests require verifiable test evidence; live version replacement and recovery remain IPT-012.
- [ ] IPT-015 Release RC1 after approval.
  - Requires: IPT-014.
  - Done: All RC1 changes integrated into main; application-specific release tag `immich-tools-v0.1.0-rc1`.

## Optional — Reverse proxy (not an RC1 release blocker)

- [ ] IPT-018 Document and verify an optional Caddy HTTPS reverse-proxy example for Immich and Immich Tools.
  - After: IPT-009 and IPT-010 (working direct connections).
  - Done: Both applications reachable via separate HTTPS hostnames using an existing local TLS certificate; application URL and cookie settings verified where required; anonymized example in the Immich Tools README.
  - Scope: Optional manual configuration only; no Caddy dependency or changes to the installers. Certificate details, DNS and Caddy placement to be determined when this task is started.

## Blockers

- IPT-012: Actual application upgrade and backup restoration remain untested; no newer stable application release at review. Installation, service restart, no-release update and representative integration verified.

## Tracking

- Mark complete only after the stated acceptance criterion is met; add commit SHA or concise verification result. Review each installer change against existing Core/addon mechanisms; remove unnecessary deviations.
- Update blockers in place. Next task = finalize IPT-012 and IPT-014 before RC1 release.
- Integrate completed increments into main; remove merged feature branches. No RC1 tag until IPT-015.
