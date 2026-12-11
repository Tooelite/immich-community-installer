# Immich patch maintenance

The Community Scripts release pin in `ct/immich.sh` and `install/immich-install.sh` is authoritative. Both must agree.

## Candidate

`patch-v3.4.2.sh` changes the library scan, exclusion reconciliation, watcher removal and automatic trash expiration behavior. It also updates upstream regression tests. The patch uses the native admin configuration switch **Protect existing assets** (`library.protectExistingAssets`), enabled by default. The switch is stored in the normal Immich system configuration. Switching it off restores the original behavior for all four paths. Manual deletion paths remain unchanged. Stale external-library entries can remain until manual cleanup; external file renames may create additional entries. While protection is enabled, automatic expiration is disabled globally, including uploaded assets. Switching protection off permits subsequent scans and automatic expiry to remove missing or expired assets.

The patch checks the original Git blob IDs of all changed files before applying a unified diff. A changed input is rejected rather than guessed. The upstream release commit is recorded in the version-specific script for review and CI. The runtime installer checks the patch digest and affected file blobs, not every file in the release archive.

## Verification and release

- Compare the pinned release against the last reviewed upstream release with Git diff. Review all new destructive paths and relevant dependencies, not only patch hunks.
- Run the release gate tests and apply the candidate to a clean upstream checkout.
- Run the patched service tests, TypeScript build and relevant upstream tests.
- Validate a real installation and update in a disposable Proxmox LXC, including the generated `/usr/bin/update` origin and a blocked update.
- Only after review, add `approved-vX.Y.Z.sha256` containing the exact SHA-256 digest of `patch-vX.Y.Z.sh` and merge the reviewed changes. Never generate an approval automatically.

No production approval is included in the initial candidate. The existing upstream install/build steps are retained; this does not provide transactional rollback for a failed build or migration.

## Roadmap

- Establish a passing compatibility CI baseline and verify native LXC setup/update.
- Extend regression coverage to database-level retention and manual deletion.
- Add targeted AST-based comparison of deletion-related code and evaluate changes in dependencies.
