# Immich Tools LXC — RC1

## Scope

- Repository: Tooelite/immich-lxc-installers.
- Integration branch: `main`; merge completed increments promptly.
- Independent unprivileged LXC; no Docker; upstream Community Scripts Core.
- Application baseline: Immich Power Tools v0.26.0; verify target Immich compatibility.
- New paths: `ct/immich-tools.sh`, `install/immich-tools-install.sh`.
- Existing Immich application build and patches remain unchanged.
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
  - Candidate table-level grants: CONNECT on Immich DB, USAGE on public, SELECT on asset, asset_exif, album, album_asset, album_user, person, asset_face, face_search, tag, "user"; no PG DML/DDL grants. Similar-face search requires existing vector support. Validate actual permissions/schema against target Immich in IPT-009.
  - [Auth](https://github.com/immich-power-tools/immich-power-tools/blob/v0.26.0/src/handlers/serverUtils/user.utils.ts): Immich session by default, global API key optional and shared identity; SELECT 1 is checked before authenticated access. Static analysis only; runtime compatibility not proven.

## M1 — Native installer

- [x] IPT-017 Maintain LXC resource recommendation and defaults.
  - Requires: IPT-002.
  - Done: CPU/RAM/disk defaults match CT script and README; build/update RAM floor enforced; runtime figures only after measurement.
  - Evidence: `1e83046`; 2 vCPU / 4096 MiB / 12 GiB / Debian 13 match README; RAM floor from addon, CPU/disk defaults from [Vane](https://github.com/community-scripts/ProxmoxVE/blob/main/ct/vane.sh). Runtime sufficiency pending IPT-008.

- [x] IPT-005 Implement CT script using existing Core provisioning and release helpers.
  - Requires: IPT-002, IPT-003.
  - Done: Independent app slug, defaults, repository origin and update entrypoint.
  - Evidence: `1e83046`; Core variables derive `immich-tools-install`; standard start/build_container/description and generated update entrypoint retained.
- [x] IPT-006 Implement install script using addon build sequence and minimal dependencies.
  - Requires: IPT-005.
  - Done: Frozen lockfile, complete standalone runtime, native modules, persistent configuration/database.
  - Evidence: `1e83046`; addon build sequence retained, both Bash scripts pass `bash -n` (local files matched Git blob hashes). Latest release checked: v0.26.0. Build not executed.
- [x] IPT-007 Configure non-root systemd service and external Immich connection.
  - Requires: IPT-004, IPT-006.
  - Done: No local Immich/DB prerequisite; secrets protected; network configuration explicit.
  - Evidence: `1e83046`; independent systemd service, persistent environment file and SQLite path; remote parameters supplied after install.
- [ ] IPT-008 Verify clean LXC install.
  - Requires: IPT-007.
  - Done: Shell syntax valid; build, service startup and HTTP healthcheck successful; confirm recommended resources suffice.

## M2 — Integration

- [ ] IPT-009 Configure PostgreSQL connectivity to existing Immich.
  - Requires: IPT-004, IPT-008.
  - Done: Required SQL access works; no automatic changes to Immich LXC.
- [ ] IPT-010 Verify API login and representative read/write operations on test data.
  - Requires: IPT-009.
  - Done: Immich login, SQL-backed view and one reversible API edit succeed.

## M3 — Update

- [x] IPT-011 Implement native update using Core release helpers.
  - Requires: IPT-006, IPT-007.
  - Done: Rebuild/activate release, preserve config and SQLite; failed build does not destroy working runtime.
  - Evidence: `1e83046`; existing Core release helpers with staging target; active service stopped only after successful build, previous runtime retained. Live update/recovery pending IPT-012.
- [ ] IPT-012 Verify restart, update and recovery.
  - Requires: IPT-010, IPT-011.
  - Done: Service survives restart; update retains data; previous working state recoverable.

## RC1

- [x] IPT-016 Separate application READMEs and root installer index.
  - Evidence: `72213c4`, `2fa627c`, `d96ca5c`, `6deb6b5`. Existing Immich documentation moved; upstream linked.

- [ ] IPT-013 Verify installer and updater repository origin.
  - Requires: IPT-003.
  - Done: Canonical installer and update URLs verified; no broken references.
  - Partial: Canonical Immich origin implemented in `48df7a1`; Immich Tools origin implemented in `1e83046`; live LXC verification pending.
- [ ] IPT-014 Review RC1 installer diff and install command.
  - Requires: IPT-008, IPT-010, IPT-012, IPT-013, IPT-016, IPT-017.
  - Done: Existing Immich build and patches unchanged; main-origin installer/update verified; minimal usage instructions.
- [ ] IPT-015 Release RC1 after approval.
  - Requires: IPT-014.
  - Done: All RC1 changes integrated into main; application-specific release tag `immich-tools-v0.1.0-rc1`.

## Blockers

- IPT-009: Candidate read-only grants identified; actual target Immich schema/version and network topology unverified.
- IPT-008 / IPT-010 / IPT-012: Proxmox test LXC and Immich test instance required. Both scripts pass Bash syntax checks; no LXC build or service test performed.
- IPT-013: Live LXC updater and canonical raw URL reachability not yet verified.

## Tracking

- Mark complete only after the stated acceptance criterion is met; add commit SHA or concise verification result. Review each installer change against existing Core/addon mechanisms; remove unnecessary deviations.
- Update blockers in place. Next task = IPT-008: clean Proxmox LXC installation; then IPT-009/010 integration. Continue with update validation in IPT-012.
- Integrate completed increments into main; remove merged feature branches. No RC1 tag until IPT-015.
