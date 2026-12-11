#!/usr/bin/env bash
# Immich v3.4.2 manual deletion policy. Candidate until separately approved.
set -euo pipefail

expected_ref='b6b4b80df113656bfa4872cab31c7319e89438a9'
[[ $# == 2 && "$1" == 'v3.4.2' ]] || { echo 'Expected v3.4.2 and a source directory' >&2; exit 64; }
cd -- "$2"
check_blob() {
  local expected="$1" file="$2" actual
  actual="$(git hash-object -- "$file")" || return 1
  [[ "$actual" == "$expected" ]] || { printf 'Unexpected upstream blob: %s\n' "$file" >&2; return 1; }
}
# GitHub release archives do not include .git; validate the original file blobs.
check_blob 'f63e5696d7d6ca8889d7cf0c51babb4678a15b68' 'server/src/services/library.service.ts'
  check_blob 'e53d20f64788619a0fd2ff4d0c95d93f0315e717' 'server/src/services/asset.service.ts'
  check_blob '601a6d31f82b128cf7ae7e53633e7a7a340753bf' 'server/src/services/library.service.spec.ts'
  check_blob 'a30753fbd354b2e674ad2ecf314e8ecd2f5b79b1' 'server/src/services/asset.service.spec.ts'
patch_file="$(mktemp)"
trap 'rm -f -- "$patch_file"' EXIT
cat >"$patch_file" <<'IMMICH_PATCH'
diff --git a/server/src/services/library.service.ts b/server/src/services/library.service.ts
--- a/server/src/services/library.service.ts
+++ b/server/src/services/library.service.ts
@@ -588,9 +588,9 @@
       }
 
       this.logger.debug(
-        `Asset ${asset.originalPath} is no longer on disk or is inaccessible because of permissions, marking offline in library ${asset.libraryId}`,
+        `Asset ${asset.originalPath} is inaccessible; retaining the existing library entry`,
       );
-      return AssetSyncResult.OFFLINE;
+      return AssetSyncResult.DO_NOTHING;
     }
 
     if (asset.isOffline && asset.status !== AssetStatus.Deleted) {
@@ -679,14 +679,7 @@
 
   @OnJob({ name: JobName.LibraryRemoveAsset, queue: QueueName.Library })
   async handleAssetRemoval(job: JobOf<JobName.LibraryRemoveAsset>): Promise<JobStatus> {
-    // This is only for handling file unlink events via the file watcher
-    this.logger.verbose(`Deleting asset(s) ${job.paths} from library ${job.libraryId}`);
-    for (const assetPath of job.paths) {
-      const asset = await this.assetRepository.getByLibraryIdAndOriginalPath(job.libraryId, assetPath);
-      if (asset) {
-        await this.assetRepository.remove(asset);
-      }
-    }
+    this.logger.verbose(`Ignoring automatic removal of ${job.paths.length} asset(s) from library ${job.libraryId}`);
 
     return JobStatus.Success;
   }
@@ -704,23 +697,7 @@
       return JobStatus.Success;
     }
 
-    this.logger.log(
-      `Checking ${assetCount} asset(s) against import paths and exclusion patterns in library ${library.id}...`,
-    );
-
-    const affectedAssetCount = await this.assetRepository.detectOfflineExternalAssets(
-      library.id,
-      createLibraryMatcher(library),
-    );
-
-    this.logger.log(
-      `${affectedAssetCount} asset(s) out of ${assetCount} were offlined due to import paths and/or exclusion pattern(s) in library ${library.id}`,
-    );
-
-    if (affectedAssetCount === assetCount) {
-      return JobStatus.Success;
-    }
-
+    // Existing entries are retained even when import paths or exclusion rules change.
     this.logger.log(`Scanning library ${library.id} for assets missing from disk...`);
 
     let count = 0;
diff --git a/server/src/services/asset.service.ts b/server/src/services/asset.service.ts
--- a/server/src/services/asset.service.ts
+++ b/server/src/services/asset.service.ts
@@ -1,6 +1,5 @@
 import { BadRequestException, Injectable } from '@nestjs/common';
 import { isUndefined, omitBy } from 'lodash-es';
-import { DateTime, Duration } from 'luxon';
 import type { AssetFile } from 'src/database.js';
 import { OnJob } from 'src/decorators.js';
 import { AssetResponseDto, SanitizedAssetResponseDto, mapAsset } from 'src/dtos/asset-response.dto.js';
@@ -278,22 +277,8 @@
 
   @OnJob({ name: JobName.AssetDeleteCheck, queue: QueueName.BackgroundTask })
   async handleAssetDeletionCheck(): Promise<JobStatus> {
-    const config = await this.getConfig({ withCache: false });
-    const trashedDays = config.trash.enabled ? config.trash.days : 0;
-    const trashedBefore = DateTime.now()
-      .minus(Duration.fromObject({ days: trashedDays }))
-      .toJSDate();
-
-    let count = 0;
-    for await (const assets of batched(this.assetJobRepository.streamForDeletedJob(trashedBefore))) {
-      await this.jobRepository.queueAll(
-        assets.map(({ id }) => ({ name: JobName.AssetDelete, data: { id, deleteOnDisk: true } })),
-      );
-      count += assets.length;
-    }
-    if (count > 0) {
-      this.logger.log(`Automatically queued ${count} expired trash asset(s) for deletion`);
-    }
+    // Expiration is disabled; explicit user deletion uses the existing trash service.
+    this.logger.debug('Automatic trash expiration disabled');
 
     return JobStatus.Success;
   }
diff --git a/server/src/services/library.service.spec.ts b/server/src/services/library.service.spec.ts
--- a/server/src/services/library.service.spec.ts
+++ b/server/src/services/library.service.spec.ts
@@ -273,35 +273,28 @@
   });
 
   describe('handleQueueSyncAssets', () => {
-    it('should offline assets outside the import paths or covered by an exclusion pattern', async () => {
+    it('should retain assets outside changed import paths and exclusion patterns', async () => {
       const library = factory.library({ importPaths: ['/import/'], exclusionPatterns: ['**/raw/**'] });
-      const asset = AssetFactory.create({ libraryId: library.id, originalPath: '/import/photo.jpg' });
-
-      mocks.library.get.mockResolvedValue(library);
-      mocks.asset.getLibraryAssetCount.mockResolvedValue(3);
-      mocks.asset.detectOfflineExternalAssets.mockResolvedValue(2);
-      mocks.library.streamAssetIds.mockReturnValue(makeStream([asset]));
-
-      await expect(sut.handleQueueSyncAssets({ id: library.id })).resolves.toBe(JobStatus.Success);
-
-      expect(mocks.asset.detectOfflineExternalAssets).toHaveBeenCalledWith(library.id, expect.any(Function));
-      const [, isInLibrary] = mocks.asset.detectOfflineExternalAssets.mock.calls[0];
-      expect(isInLibrary('/import/photo.jpg')).toBe(true);
-      expect(isInLibrary('/elsewhere/photo.jpg')).toBe(false);
-      expect(isInLibrary('/import/RAW/photo.jpg')).toBe(false);
-    });
-
-    it('should not queue asset sync when every asset was offlined', async () => {
-      const library = factory.library({ importPaths: ['/import/'] });
+      const asset = AssetFactory.create({ libraryId: library.id, originalPath: '/elsewhere/photo.jpg' });
 
       mocks.library.get.mockResolvedValue(library);
       mocks.asset.getLibraryAssetCount.mockResolvedValue(1);
-      mocks.asset.detectOfflineExternalAssets.mockResolvedValue(1);
+      mocks.library.streamAssetIds.mockReturnValue(makeStream([asset]));
 
       await expect(sut.handleQueueSyncAssets({ id: library.id })).resolves.toBe(JobStatus.Success);
 
-      expect(mocks.library.streamAssetIds).not.toHaveBeenCalled();
-      expect(mocks.job.queue).not.toHaveBeenCalled();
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
     });
 
     it('should skip an empty library', async () => {
@@ -347,8 +340,22 @@
     });
   });
 
+  describe('handleAssetRemoval', () => {
+    it('should retain an existing asset after a watcher unlink job', async () => {
+      const asset = AssetFactory.create({ libraryId: 'library-id', isExternal: true });
+      mocks.asset.getByLibraryIdAndOriginalPath.mockResolvedValue(asset);
+
+      await expect(
+        sut.handleAssetRemoval({ libraryId: 'library-id', paths: [asset.originalPath] }),
+      ).resolves.toBe(JobStatus.Success);
+
+      expect(mocks.asset.remove).not.toHaveBeenCalled();
+      expect(mocks.asset.updateAll).not.toHaveBeenCalled();
+    });
+  });
+
   describe('handleSyncAssets', () => {
-    it('should offline assets no longer on disk', async () => {
+    it('should retain assets no longer on disk', async () => {
       const asset = AssetFactory.create({ libraryId: 'library-id', isExternal: true });
       const mockAssetJob: ILibraryBulkIdsJob = {
         assetIds: [asset.id],
@@ -364,13 +371,11 @@
 
       await expect(sut.handleSyncAssets(mockAssetJob)).resolves.toBe(JobStatus.Success);
 
-      expect(mocks.asset.updateAll).toHaveBeenCalledWith([asset.id], {
-        isOffline: true,
-        deletedAt: expect.anything(),
-      });
+      expect(mocks.asset.updateAll).not.toHaveBeenCalled();
+      expect(mocks.asset.remove).not.toHaveBeenCalled();
     });
 
-    it('should set assets deleted from disk as offline', async () => {
+    it('should retain assets when a storage read fails', async () => {
       const asset = AssetFactory.create({ libraryId: 'library-id', isExternal: true });
       const mockAssetJob: ILibraryBulkIdsJob = {
         assetIds: [asset.id],
@@ -386,10 +391,8 @@
 
       await expect(sut.handleSyncAssets(mockAssetJob)).resolves.toBe(JobStatus.Success);
 
-      expect(mocks.asset.updateAll).toHaveBeenCalledWith([asset.id], {
-        isOffline: true,
-        deletedAt: expect.anything(),
-      });
+      expect(mocks.asset.updateAll).not.toHaveBeenCalled();
+      expect(mocks.asset.remove).not.toHaveBeenCalled();
     });
 
     it('should do nothing with offline assets deleted from disk', async () => {
diff --git a/server/src/services/asset.service.spec.ts b/server/src/services/asset.service.spec.ts
--- a/server/src/services/asset.service.spec.ts
+++ b/server/src/services/asset.service.spec.ts
@@ -1,5 +1,4 @@
 import { BadRequestException } from '@nestjs/common';
-import { DateTime } from 'luxon';
 import { AssetJobName, AssetStatsResponseDto } from 'src/dtos/asset.dto.js';
 import { AssetEditAction } from 'src/dtos/editing.dto.js';
 import {
@@ -534,40 +533,18 @@
   });
 
   describe('handleAssetDeletionCheck', () => {
-    beforeAll(() => {
-      vi.useFakeTimers();
-    });
-
-    afterAll(() => {
-      vi.useRealTimers();
-    });
-
-    it('should immediately queue assets for deletion if trash is disabled', async () => {
-      const asset = AssetFactory.create();
-
-      mocks.assetJob.streamForDeletedJob.mockReturnValue(makeStream([asset]));
-      mocks.systemMetadata.get.mockResolvedValue({ trash: { enabled: false } });
-
-      await expect(sut.handleAssetDeletionCheck()).resolves.toBe(JobStatus.Success);
-
-      expect(mocks.assetJob.streamForDeletedJob).toHaveBeenCalledWith(new Date());
-      expect(mocks.job.queueAll).toHaveBeenCalledWith([
-        { name: JobName.AssetDelete, data: { id: asset.id, deleteOnDisk: true } },
-      ]);
-    });
-
-    it('should queue assets for deletion after trash duration', async () => {
+    it.each([
+      { enabled: false, days: 0 },
+      { enabled: true, days: 7 },
+    ])('should not automatically delete expired assets with trash settings %j', async (trash) => {
       const asset = AssetFactory.create();
-
       mocks.assetJob.streamForDeletedJob.mockReturnValue(makeStream([asset]));
-      mocks.systemMetadata.get.mockResolvedValue({ trash: { enabled: true, days: 7 } });
+      mocks.systemMetadata.get.mockResolvedValue({ trash });
 
       await expect(sut.handleAssetDeletionCheck()).resolves.toBe(JobStatus.Success);
 
-      expect(mocks.assetJob.streamForDeletedJob).toHaveBeenCalledWith(DateTime.now().minus({ days: 7 }).toJSDate());
-      expect(mocks.job.queueAll).toHaveBeenCalledWith([
-        { name: JobName.AssetDelete, data: { id: asset.id, deleteOnDisk: true } },
-      ]);
+      expect(mocks.assetJob.streamForDeletedJob).not.toHaveBeenCalled();
+      expect(mocks.job.queueAll).not.toHaveBeenCalled();
     });
   });
 
IMMICH_PATCH
git apply --check "$patch_file"
git apply "$patch_file"
printf 'Applied manual deletion patch to Immich v3.4.2 (%s)\n' "$expected_ref"
