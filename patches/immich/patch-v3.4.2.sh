#!/usr/bin/env bash
# Retain external library entries when originals disappear; keep manual deletion.
# The installer runs this after source extraction and before the server/web build.
set -euo pipefail

# Release commit checked by CI. Runtime archives are checked by file blob below.
expected_ref='b6b4b80df113656bfa4872cab31c7319e89438a9'
[[ $# == 2 && "$1" == 'v3.4.2' ]] || { echo 'Expected v3.4.2 and a source directory' >&2; exit 64; }
cd -- "$2"
check_blob() {
  local expected="$1" file="$2" actual
  actual="$(git hash-object -- "$file")" || return 1
  [[ "$actual" == "$expected" ]] || { printf 'Unexpected upstream blob: %s\n' "$file" >&2; return 1; }
}
# GitHub release archives do not include .git; validate the original file blobs.
check_blob '8854d30d4f84c1f2e0753ac53d23ff9603b16129' 'server/src/dtos/config.dto.ts'
check_blob 'f63e5696d7d6ca8889d7cf0c51babb4678a15b68' 'server/src/services/library.service.ts'
check_blob 'e53d20f64788619a0fd2ff4d0c95d93f0315e717' 'server/src/services/asset.service.ts'
check_blob '601a6d31f82b128cf7ae7e53633e7a7a340753bf' 'server/src/services/library.service.spec.ts'
check_blob 'a30753fbd354b2e674ad2ecf314e8ecd2f5b79b1' 'server/src/services/asset.service.spec.ts'
check_blob '2bce1b7a7e68717e2ebad33567c06b477d93c602' 'packages/sdk/src/fetch-client.ts'
check_blob '38d199e160c86c9d7133c83bf90c33bcd219cb95' 'web/src/routes/admin/system-settings/LibrarySettings.svelte'
check_blob 'd598a48b8328e24d218d66eb2efe0a40c4d62b3f' 'i18n/en.json'
check_blob '9b75e22bbb130153ec960e0489a8f43810b6d8fa' 'i18n/de.json'
check_blob '61b1c496575dc4e94401ba158c90335398febf90' 'server/src/services/system-config.service.spec.ts'
check_blob '1e968eda86b78ed8f1f61c518109d83d99df3d03' 'server/src/services/metadata.service.ts'
check_blob '255889eae6c895a5516ed619b576cec041d28f97' 'server/src/services/metadata.service.spec.ts'
patch_file="$(mktemp)"
trap 'rm -f -- "$patch_file"' EXIT
cat >"$patch_file" <<'IMMICH_PATCH'
diff --git a/server/src/dtos/config.dto.ts b/server/src/dtos/config.dto.ts
--- a/server/src/dtos/config.dto.ts
+++ b/server/src/dtos/config.dto.ts
@@ -412,6 +412,8 @@
     theme: z.object({ customCss: z.string().describe('Custom CSS for theming') }).meta({ id: 'AdminConfigThemeDto' }),
     library: z
       .object({
+        // Missing configuration on older installations must enable protection.
+        protectExistingAssets: configBool.default(true).describe('Prevent automatic library removal and trash expiration'),
         scan: z
           .object({
             enabled: configBool.describe('Enabled'),
@@ -780,6 +782,7 @@
     customCss: '',
   },
   library: {
+    protectExistingAssets: true,
     scan: {
       enabled: true,
       cronExpression: CronExpression.EVERY_DAY_AT_MIDNIGHT,
diff --git a/server/src/services/library.service.ts b/server/src/services/library.service.ts
--- a/server/src/services/library.service.ts
+++ b/server/src/services/library.service.ts
@@ -482,6 +482,8 @@
 
   @OnJob({ name: JobName.LibrarySyncAssets, queue: QueueName.Library })
   async handleSyncAssets(job: JobOf<JobName.LibrarySyncAssets>): Promise<JobStatus> {
+    // Read the current setting when the job runs, not when it is queued.
+    const { library: { protectExistingAssets } } = await this.getConfig({ withCache: false });
     const assets = await this.assetJobRepository.getForSyncAssets(job.assetIds);
     const isInLibrary = createLibraryMatcher(job);
 
@@ -500,7 +502,7 @@
     for (let i = 0; i < assets.length; i++) {
       const asset = assets[i];
       const stat = stats[i];
-      const action = this.checkExistingAsset(asset, stat);
+      const action = this.checkExistingAsset(asset, stat, protectExistingAssets);
       switch (action) {
         case AssetSyncResult.DO_NOTHING: {
           break;
@@ -577,8 +579,15 @@
       fileModifiedAt: Date;
     },
     stat: Stats | null,
+    protectExistingAssets: boolean,
   ): AssetSyncResult {
     if (!stat) {
+      // A failed stat can also mean a disconnected mount; retain the asset ID.
+      if (protectExistingAssets !== false) {
+        this.logger.debug(`Retaining inaccessible asset ${asset.originalPath} in library ${asset.libraryId}`);
+        return AssetSyncResult.DO_NOTHING;
+      }
+
       // File not found on disk or permission error
       if (asset.isOffline) {
         this.logger.verbose(
@@ -679,6 +688,13 @@
 
   @OnJob({ name: JobName.LibraryRemoveAsset, queue: QueueName.Library })
   async handleAssetRemoval(job: JobOf<JobName.LibraryRemoveAsset>): Promise<JobStatus> {
+    const { library } = await this.getConfig({ withCache: false });
+    // Unlink events cannot distinguish a removed file from a lost mount.
+    if (library.protectExistingAssets !== false) {
+      this.logger.verbose(`Retaining assets after watcher unlink in library ${job.libraryId}`);
+      return JobStatus.Success;
+    }
+
     // This is only for handling file unlink events via the file watcher
     this.logger.verbose(`Deleting asset(s) ${job.paths} from library ${job.libraryId}`);
     for (const assetPath of job.paths) {
@@ -704,21 +720,25 @@
       return JobStatus.Success;
     }
 
-    this.logger.log(
-      `Checking ${assetCount} asset(s) against import paths and exclusion patterns in library ${library.id}...`,
-    );
+    const { library: config } = await this.getConfig({ withCache: false });
+    // Exclusion changes must not offline existing assets in protected mode.
+    if (config.protectExistingAssets === false) {
+      this.logger.log(
+        `Checking ${assetCount} asset(s) against import paths and exclusion patterns in library ${library.id}...`,
+      );
 
-    const affectedAssetCount = await this.assetRepository.detectOfflineExternalAssets(
-      library.id,
-      createLibraryMatcher(library),
-    );
+      const affectedAssetCount = await this.assetRepository.detectOfflineExternalAssets(
+        library.id,
+        createLibraryMatcher(library),
+      );
 
-    this.logger.log(
-      `${affectedAssetCount} asset(s) out of ${assetCount} were offlined due to import paths and/or exclusion pattern(s) in library ${library.id}`,
-    );
+      this.logger.log(
+        `${affectedAssetCount} asset(s) out of ${assetCount} were offlined due to import paths and/or exclusion pattern(s) in library ${library.id}`,
+      );
 
-    if (affectedAssetCount === assetCount) {
-      return JobStatus.Success;
+      if (affectedAssetCount === assetCount) {
+        return JobStatus.Success;
+      }
     }
 
     this.logger.log(`Scanning library ${library.id} for assets missing from disk...`);
diff --git a/server/src/services/asset.service.ts b/server/src/services/asset.service.ts
--- a/server/src/services/asset.service.ts
+++ b/server/src/services/asset.service.ts
@@ -279,6 +279,12 @@
   @OnJob({ name: JobName.AssetDeleteCheck, queue: QueueName.BackgroundTask })
   async handleAssetDeletionCheck(): Promise<JobStatus> {
     const config = await this.getConfig({ withCache: false });
+    // Skip scheduled expiry only; explicit trash and delete jobs stay available.
+    if (config.library.protectExistingAssets !== false) {
+      return JobStatus.Success;
+    }
+
+
     const trashedDays = config.trash.enabled ? config.trash.days : 0;
     const trashedBefore = DateTime.now()
       .minus(Duration.fromObject({ days: trashedDays }))
diff --git a/server/src/services/library.service.spec.ts b/server/src/services/library.service.spec.ts
--- a/server/src/services/library.service.spec.ts
+++ b/server/src/services/library.service.spec.ts
@@ -273,7 +273,31 @@
   });
 
   describe('handleQueueSyncAssets', () => {
+    it('should retain excluded assets by default and continue checking existing assets', async () => {
+      const library = factory.library({ importPaths: ['/import/'], exclusionPatterns: ['**/raw/**'] });
+      const asset = AssetFactory.create({ libraryId: library.id, originalPath: '/elsewhere/photo.jpg' });
+      mocks.library.get.mockResolvedValue(library);
+      mocks.asset.getLibraryAssetCount.mockResolvedValue(1);
+      mocks.library.streamAssetIds.mockReturnValue(makeStream([asset]));
+
+      await expect(sut.handleQueueSyncAssets({ id: library.id })).resolves.toBe(JobStatus.Success);
+
+      expect(mocks.asset.detectOfflineExternalAssets).not.toHaveBeenCalled();
+      expect(mocks.job.queue).toHaveBeenCalledWith({
+        name: JobName.LibrarySyncAssets,
+        data: {
+          libraryId: library.id,
+          importPaths: library.importPaths,
+          exclusionPatterns: library.exclusionPatterns,
+          assetIds: [asset.id],
+          progressCounter: 1,
+          totalAssets: 1,
+        },
+      });
+    });
+
     it('should offline assets outside the import paths or covered by an exclusion pattern', async () => {
+      mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets: false } });
       const library = factory.library({ importPaths: ['/import/'], exclusionPatterns: ['**/raw/**'] });
       const asset = AssetFactory.create({ libraryId: library.id, originalPath: '/import/photo.jpg' });
 
@@ -292,6 +316,7 @@
     });
 
     it('should not queue asset sync when every asset was offlined', async () => {
+      mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets: false } });
       const library = factory.library({ importPaths: ['/import/'] });
 
       mocks.library.get.mockResolvedValue(library);
@@ -347,8 +372,50 @@
     });
   });
 
+  describe('handleAssetRemoval', () => {
+    it.each([undefined, true, false])('handles watcher unlink with protection %s', async (protectExistingAssets) => {
+      const asset = AssetFactory.create({ libraryId: 'library-id', isExternal: true });
+      mocks.asset.getByLibraryIdAndOriginalPath.mockResolvedValue(asset);
+      if (protectExistingAssets !== undefined) {
+        mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets } });
+      }
+
+      await expect(
+        sut.handleAssetRemoval({ libraryId: 'library-id', paths: [asset.originalPath] }),
+      ).resolves.toBe(JobStatus.Success);
+
+      if (protectExistingAssets === false) {
+        expect(mocks.asset.remove).toHaveBeenCalledWith(asset);
+      } else {
+        expect(mocks.asset.remove).not.toHaveBeenCalled();
+        expect(mocks.asset.updateAll).not.toHaveBeenCalled();
+      }
+    });
+  });
+
   describe('handleSyncAssets', () => {
+    it.each(['ENOENT', 'EACCES', 'EIO'])('retains existing assets by default on %s', async (code) => {
+      const asset = AssetFactory.create({ libraryId: 'library-id', isExternal: true });
+      mocks.assetJob.getForSyncAssets.mockResolvedValue([asset]);
+      mocks.storage.stat.mockRejectedValue(new Error(code));
+
+      await expect(
+        sut.handleSyncAssets({
+          assetIds: [asset.id],
+          libraryId: newUuid(),
+          importPaths: ['/'],
+          exclusionPatterns: [],
+          totalAssets: 1,
+          progressCounter: 0,
+        }),
+      ).resolves.toBe(JobStatus.Success);
+
+      expect(mocks.asset.updateAll).not.toHaveBeenCalled();
+      expect(mocks.asset.remove).not.toHaveBeenCalled();
+    });
+
     it('should offline assets no longer on disk', async () => {
+      mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets: false } });
       const asset = AssetFactory.create({ libraryId: 'library-id', isExternal: true });
       const mockAssetJob: ILibraryBulkIdsJob = {
         assetIds: [asset.id],
@@ -371,6 +438,7 @@
     });
 
     it('should set assets deleted from disk as offline', async () => {
+      mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets: false } });
       const asset = AssetFactory.create({ libraryId: 'library-id', isExternal: true });
       const mockAssetJob: ILibraryBulkIdsJob = {
         assetIds: [asset.id],
diff --git a/server/src/services/asset.service.spec.ts b/server/src/services/asset.service.spec.ts
--- a/server/src/services/asset.service.spec.ts
+++ b/server/src/services/asset.service.spec.ts
@@ -534,6 +534,22 @@
   });
 
   describe('handleAssetDeletionCheck', () => {
+    it.each([true, false])('does not expire trash with protection on and trash enabled=%s', async (enabled) => {
+      mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets: true }, trash: { enabled } });
+      mocks.assetJob.streamForDeletedJob.mockReturnValue(makeStream([AssetFactory.create()]));
+
+      await expect(sut.handleAssetDeletionCheck()).resolves.toBe(JobStatus.Success);
+
+      expect(mocks.assetJob.streamForDeletedJob).not.toHaveBeenCalled();
+      expect(mocks.job.queueAll).not.toHaveBeenCalled();
+    });
+
+    it('does not expire trash with the default configuration', async () => {
+      await expect(sut.handleAssetDeletionCheck()).resolves.toBe(JobStatus.Success);
+      expect(mocks.assetJob.streamForDeletedJob).not.toHaveBeenCalled();
+      expect(mocks.job.queueAll).not.toHaveBeenCalled();
+    });
+
     beforeAll(() => {
       vi.useFakeTimers();
     });
@@ -546,7 +562,7 @@
       const asset = AssetFactory.create();
 
       mocks.assetJob.streamForDeletedJob.mockReturnValue(makeStream([asset]));
-      mocks.systemMetadata.get.mockResolvedValue({ trash: { enabled: false } });
+      mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets: false }, trash: { enabled: false } });
 
       await expect(sut.handleAssetDeletionCheck()).resolves.toBe(JobStatus.Success);
 
@@ -560,7 +576,10 @@
       const asset = AssetFactory.create();
 
       mocks.assetJob.streamForDeletedJob.mockReturnValue(makeStream([asset]));
-      mocks.systemMetadata.get.mockResolvedValue({ trash: { enabled: true, days: 7 } });
+      mocks.systemMetadata.get.mockResolvedValue({
+        library: { protectExistingAssets: false },
+        trash: { enabled: true, days: 7 },
+      });
 
       await expect(sut.handleAssetDeletionCheck()).resolves.toBe(JobStatus.Success);
 
diff --git a/packages/sdk/src/fetch-client.ts b/packages/sdk/src/fetch-client.ts
--- a/packages/sdk/src/fetch-client.ts
+++ b/packages/sdk/src/fetch-client.ts
@@ -193,6 +193,8 @@
     enabled: boolean;
 };
 export type AdminConfigLibraryDto = {
+    /** Prevent automatic library removal and trash expiration */
+    protectExistingAssets: boolean;
     scan: AdminConfigLibraryScanDto;
     watch: AdminConfigLibraryWatchDto;
 };
diff --git a/web/src/routes/admin/system-settings/LibrarySettings.svelte b/web/src/routes/admin/system-settings/LibrarySettings.svelte
--- a/web/src/routes/admin/system-settings/LibrarySettings.svelte
+++ b/web/src/routes/admin/system-settings/LibrarySettings.svelte
@@ -32,6 +32,14 @@
   <div in:fade={{ duration: 500 }}>
     <form autocomplete="off" onsubmit={(event) => event.preventDefault()}>
       <div class="ms-4 mt-4 flex flex-col gap-4">
+        <SettingSwitch
+          title={$t('admin.library_protect_existing_assets')}
+          subtitle={$t('admin.library_protect_existing_assets_description')}
+          {disabled}
+          bind:checked={configToEdit.library.protectExistingAssets}
+          isEdited={configToEdit.library.protectExistingAssets !== config.library.protectExistingAssets}
+        />
+
         <SettingAccordion
           key="library-watching"
           title={$t('admin.library_watching_settings')}
diff --git a/i18n/en.json b/i18n/en.json
--- a/i18n/en.json
+++ b/i18n/en.json
@@ -143,6 +143,8 @@
     "library_deleted": "Library deleted",
     "library_details": "Library details",
     "library_folder_description": "Specify a folder to import. This folder, including subfolders, will be scanned for images and videos.",
+    "library_protect_existing_assets": "Protect existing assets",
+    "library_protect_existing_assets_description": "Prevents automatic removal of missing or excluded external library assets and automatic trash expiration for all assets. Manual deletion remains available. Turning this off restores standard Immich behavior.",
     "library_remove_exclusion_pattern_prompt": "Are you sure you want to remove this exclusion pattern?",
     "library_remove_folder_prompt": "Are you sure you want to remove this import folder?",
     "library_scanning": "Periodic Scanning",
diff --git a/i18n/de.json b/i18n/de.json
--- a/i18n/de.json
+++ b/i18n/de.json
@@ -137,6 +137,8 @@
     "library_deleted": "Bibliothek gelöscht",
     "library_details": "Bibliotheksdetails",
     "library_folder_description": "Spezifiziere einen Ordner zum Importieren. Dieser Ordner wird einschließlich aller Unterordner nach Bildern und Videos durchsucht.",
+    "library_protect_existing_assets": "Vorhandene Medien schützen",
+    "library_protect_existing_assets_description": "Verhindert das automatische Entfernen fehlender oder ausgeschlossener Medien externer Bibliotheken und das automatische Leeren des Papierkorbs für alle Medien. Manuelles Löschen bleibt möglich. Beim Ausschalten gilt wieder das normale Immich-Verhalten.",
     "library_remove_exclusion_pattern_prompt": "Bist du sicher, dass du dieses Ausschlussmuster entfernen möchtest?",
     "library_remove_folder_prompt": "Bist du sicher, dass du diesen Import-Ordner entfernen möchtest?",
     "library_scanning": "Periodisches Scannen",
diff --git a/server/src/services/system-config.service.spec.ts b/server/src/services/system-config.service.spec.ts
--- a/server/src/services/system-config.service.spec.ts
+++ b/server/src/services/system-config.service.spec.ts
@@ -10,6 +10,7 @@
   OAuthTokenEndpointAuthMethod,
   QueueName,
   ReleaseChannel,
+  SystemMetadataKey,
   ToneMapping,
   TranscodeHardwareAcceleration,
   TranscodePolicy,
@@ -225,6 +226,7 @@
     customCss: '',
   },
   library: {
+    protectExistingAssets: true,
     scan: {
       enabled: true,
       cronExpression: '0 0 * * *',
@@ -502,6 +504,27 @@
   });
 
   describe('updateConfig', () => {
+    it('should persist the protection switch and restore its enabled default', async () => {
+      const off = { ...defaults, library: { ...defaults.library, protectExistingAssets: false } };
+      mocks.systemMetadata.get
+        .mockResolvedValueOnce({})
+        .mockResolvedValueOnce({ library: { protectExistingAssets: false } });
+
+      const disabled = await sut.updateAdminConfig(off);
+      expect(disabled.library.protectExistingAssets).toBe(false);
+      expect(mocks.systemMetadata.set).toHaveBeenLastCalledWith(SystemMetadataKey.SystemConfig, {
+        library: { protectExistingAssets: false },
+      });
+
+      mocks.systemMetadata.get
+        .mockResolvedValueOnce({ library: { protectExistingAssets: false } })
+        .mockResolvedValueOnce({});
+
+      const enabled = await sut.updateAdminConfig(defaults);
+      expect(enabled.library.protectExistingAssets).toBe(true);
+      expect(mocks.systemMetadata.set).toHaveBeenLastCalledWith(SystemMetadataKey.SystemConfig, {});
+    });
+
     it('should update the config and emit an event', async () => {
       mocks.systemMetadata.get.mockResolvedValue(partialConfig);
       await expect(sut.updateAdminConfig(updatedConfig)).resolves.toEqual(updatedConfig);
diff --git a/server/src/services/metadata.service.ts b/server/src/services/metadata.service.ts
--- a/server/src/services/metadata.service.ts
+++ b/server/src/services/metadata.service.ts
@@ -227,7 +227,7 @@
 
   @OnJob({ name: JobName.AssetExtractMetadata, queue: QueueName.MetadataExtraction })
   async handleMetadataExtraction(data: JobOf<JobName.AssetExtractMetadata>) {
-    const [{ metadata, reverseGeocoding }, asset] = await Promise.all([
+    const [{ library, metadata, reverseGeocoding }, asset] = await Promise.all([
       this.getConfig({ withCache: true }),
       this.assetJobRepository.getForMetadataExtraction(data.id),
     ]);
@@ -395,7 +395,7 @@
     );
 
     if (this.isMotionPhoto(asset, exifTags)) {
-      tasks.push(() => this.applyMotionPhotos(asset, exifTags, dates, stats));
+      tasks.push(() => this.applyMotionPhotos(asset, exifTags, dates, stats, library.protectExistingAssets));
     }
 
     if (isFaceImportEnabled(metadata) && this.hasTaggedFaces(exifTags)) {
@@ -670,7 +670,13 @@
     return asset.type === AssetType.Image && !!(tags.MotionPhoto || tags.MicroVideo);
   }
 
-  private async applyMotionPhotos(asset: Asset, tags: ImmichTags, dates: Dates, stats: Stats) {
+  private async applyMotionPhotos(
+    asset: Asset,
+    tags: ImmichTags,
+    dates: Dates,
+    stats: Stats,
+    protectExistingAssets: boolean,
+  ) {
     const isMotionPhoto = tags.MotionPhoto;
     const isMicroVideo = tags.MicroVideo;
     const videoOffset = tags.MicroVideoOffset;
@@ -799,11 +805,15 @@
           // the old motion may be the user's own file (linked by livePhotoCID or manually), only remove ones Immich extracted
           const oldMotion = await this.assetRepository.getById(asset.livePhotoVideoId);
           const deleteOnDisk = !!oldMotion && StorageCore.isAndroidMotionPath(oldMotion.originalPath);
-          await this.jobRepository.queue({
-            name: JobName.AssetDelete,
-            data: { id: asset.livePhotoVideoId, deleteOnDisk },
-          });
-          this.logger.log(`Removed old motion photo video asset (${asset.livePhotoVideoId})`);
+          // Keep the original video record when metadata extraction replaces its link.
+          // Immich-generated motion files may still be cleaned up.
+          if (protectExistingAssets === false || deleteOnDisk) {
+            await this.jobRepository.queue({
+              name: JobName.AssetDelete,
+              data: { id: asset.livePhotoVideoId, deleteOnDisk },
+            });
+            this.logger.log(`Removed old motion photo video asset (${asset.livePhotoVideoId})`);
+          }
         }
       }
 
diff --git a/server/src/services/metadata.service.spec.ts b/server/src/services/metadata.service.spec.ts
--- a/server/src/services/metadata.service.spec.ts
+++ b/server/src/services/metadata.service.spec.ts
@@ -1007,9 +1007,10 @@
       },
       { motion: 'an external motion video', getOriginalPath: () => '/mnt/photos/IMG_0001.mov', deleteOnDisk: false },
       { motion: 'a missing motion video', getOriginalPath: undefined, deleteOnDisk: false },
-    ])(
-      'should delete $motion that does not match what is extracted (deleteOnDisk: $deleteOnDisk)',
-      async ({ getOriginalPath, deleteOnDisk }) => {
+    ].flatMap((testCase) => [true, false].map((protectExistingAssets) => ({ ...testCase, protectExistingAssets }))))(
+      'should handle replacement of $motion (protection: $protectExistingAssets)',
+      async ({ getOriginalPath, deleteOnDisk, protectExistingAssets }) => {
+        mocks.systemMetadata.get.mockResolvedValue({ library: { protectExistingAssets } });
         const motionAsset = AssetFactory.create({ type: AssetType.Video, visibility: AssetVisibility.Hidden });
         const asset = AssetFactory.create({ livePhotoVideoId: motionAsset.id });
         const oldMotion =
@@ -1028,10 +1029,12 @@
         mocks.storage.readFile.mockResolvedValue(video);
 
         await sut.handleMetadataExtraction({ id: asset.id });
-        expect(mocks.job.queue).toHaveBeenNthCalledWith(1, {
-          name: JobName.AssetDelete,
-          data: { id: motionAsset.id, deleteOnDisk },
-        });
+        const deleteJob = { name: JobName.AssetDelete, data: { id: motionAsset.id, deleteOnDisk } };
+        if (!protectExistingAssets || deleteOnDisk) {
+          expect(mocks.job.queue).toHaveBeenCalledWith(deleteJob);
+        } else {
+          expect(mocks.job.queue).not.toHaveBeenCalledWith(deleteJob);
+        }
       },
     );
 
IMMICH_PATCH
# Check every hunk before changing any source file.
git apply --check "$patch_file"
git apply "$patch_file"
printf 'Immich v3.4.2 patch applied (%s)\n' "$expected_ref"
