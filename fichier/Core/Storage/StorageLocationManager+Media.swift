//
//  StorageLocationManager+Media.swift
//  fichier
//

import Foundation
import UIKit
import AVFoundation
#if canImport(PDFKit) && !os(tvOS)
import PDFKit
#endif
import OSLog
import Wappn
import FichierKit

/// Thumbnail, streaming, document and cache-maintenance capabilities of `StorageLocationManager`.
///
/// Split out of the main file to keep navigation/connection state separate from media I/O. Thumbnail
/// work is bounded by `videoThumbnailLimiter` / `pdfThumbnailLimiter` and guarded by `expectedFolderID`
/// so results for a folder the user already left are dropped instead of cached.
extension StorageLocationManager {

    // MARK: - Download Picture / Thumbnail
    
    /// Downloads or retrieves a cached thumbnail image for a given media item.
    /// Returns a thumbnail already stored in RAM or persistent disk cache without hitting SMB or decoding.
    ///
    /// - Parameters:
    ///   - item: The target media item.
    ///   - maxDimension: Maximum pixel bounding dimension for cache key lookup.
    /// - Returns: A cached `UIImage`, or `nil` if not present in RAM or on disk.
    public func cachedThumbnail(for item: MediaItem, maxDimension: CGFloat = MediaCacheManager.standardThumbnailDimension) async -> UIImage? {
        if let cached = memoryCachedThumbnail(for: item, maxDimension: maxDimension) {
            return cached
        }
        return await promoteDiskCachedThumbnail(for: item, maxDimension: maxDimension).image
    }

    /// Downloads or extracts a thumbnail for the given item, checking memory and disk caches first.
    ///
    /// ### Multi-Tier Thumbnail Pipeline
    /// 1. **Tier 1 (RAM)**: Checks `SMBClientActor`'s in-memory `NSCache` for immediate rendering.
    /// 2. **Backend Delegation**:
    ///    - Photos Library: Delegated to `PhotoLibraryActor` (`PHCachingImageManager`).
    ///    - Local Files: Checks persistent disk cache (`MediaCacheManager`), then decodes with downsampling.
    ///    - SMB Videos: Checks disk cache, then extracts a keyframe over the network via `streamVideoThumbnail`.
    ///    - SMB Images: Checks disk cache, debounces by 40ms, and queries `SMBClientActor`.
    /// 3. **Tier 2 (Disk Storage)**: Successfully decoded images are written back to `MediaCacheManager`.
    ///
    /// - Parameters:
    ///   - item: The target media item.
    ///   - maxDimension: Maximum pixel bounding dimension for downsampling.
    /// - Returns: A decoded, downsampled `UIImage`, or `nil` if loading failed or was cancelled.
    public func downloadThumbnail(for item: MediaItem, maxDimension: CGFloat = MediaCacheManager.standardThumbnailDimension) async -> UIImage? {
        if Task.isCancelled { return nil }
        if let cached = memoryCachedThumbnail(for: item, maxDimension: maxDimension) {
            return cached
        }

        if item.phAssetIdentifier != nil {
            if let thumb = await photosWorker.fetchThumbnail(for: item, maxDimension: maxDimension) {
                worker.cacheThumbnail(thumb, forKey: "\(item.id)_thumb" as NSString)
                return thumb
            }
            return nil
        }

        if item.isAudio {
            return await FolderCoverImageResolver.shared.resolveCoverImage(
                for: item,
                in: self,
                maxDimension: maxDimension
            )
        }

        if item.localURL != nil {
            return await fetchLocalThumbnail(for: item, maxDimension: maxDimension)
        }

        let currentActive = activeFolderID
        if let current = selectedFolder {
            let cleanCurrentPath = current.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let cleanItemPath = item.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if item.shareName != current.shareName || (!cleanCurrentPath.isEmpty && cleanItemPath != cleanCurrentPath && !cleanItemPath.hasPrefix(cleanCurrentPath + "/")) {
                return nil
            }
        }

        if item.isVideo {
            return await fetchRemoteVideoThumbnail(for: item, expectedFolderID: currentActive, maxDimension: maxDimension)
        }
        if item.isPDF {
            return await fetchPDFThumbnail(for: item, expectedFolderID: currentActive, maxDimension: MediaCacheManager.standardThumbnailDimension)
        }
        return await fetchRemotePhotoThumbnail(for: item, expectedFolderID: currentActive, maxDimension: maxDimension)
    }

    nonisolated private func memoryCachedThumbnail(for item: MediaItem, maxDimension: CGFloat) -> UIImage? {
        let memoryCacheKey = "\(item.id)_thumb" as NSString
        let legacyMemoryKey = "\(item.id)_thumb_\(Int(maxDimension))" as NSString
        return worker.getCachedThumbnail(forKey: memoryCacheKey) ?? worker.getCachedThumbnail(forKey: legacyMemoryKey)
    }

    private func promoteDiskCachedThumbnail(
        for item: MediaItem,
        maxDimension: CGFloat
    ) async -> (image: UIImage?, diskKey: String) {
        let diskKey = MediaCacheManager.shared.thumbnailKey(
            for: item,
            dimension: MediaCacheManager.standardThumbnailDimension
        )
        if let diskCached = await MediaCacheManager.shared.getThumbnailAsync(for: diskKey) {
            worker.cacheThumbnail(diskCached, forKey: "\(item.id)_thumb" as NSString)
            return (diskCached, diskKey)
        }
        return (nil, diskKey)
    }

    private func storeThumbnail(
        _ thumb: UIImage,
        for item: MediaItem,
        diskKey: String?,
        linkFolder: Bool
    ) async {
        worker.cacheThumbnail(thumb, forKey: "\(item.id)_thumb" as NSString)
        if let diskKey {
            Task(priority: .utility) {
                await MediaCacheManager.shared.saveThumbnailAsync(thumb, for: diskKey)
            }
        }
        if linkFolder {
            MediaCacheManager.shared.linkFolderIcon(
                thumb,
                childPath: item.path,
                shareName: item.shareName,
                connectionID: item.connectionID,
                isVideo: item.isVideo
            )
        }
    }

    /// Resolves the thumbnail image for a folder card: newest asset for Photos albums,
    /// or linked disk folder icon for SMB, Local, and iCloud folders.
    public func fetchFolderThumbnail(
        for folder: MediaItem,
        maxDimension: CGFloat = MediaCacheManager.standardThumbnailDimension
    ) async -> UIImage? {
        if folder.locationID == StorageLocation.photosLocationID, !folder.path.isEmpty {
            return await photosWorker.fetchAlbumThumbnail(for: folder, maxDimension: maxDimension)
        }
        return await MediaCacheManager.shared.folderIcon(
            folderPath: folder.path,
            shareName: folder.shareName,
            connectionID: folder.connectionID
        )
    }

    private func fetchLocalThumbnail(for item: MediaItem, maxDimension: CGFloat) async -> UIImage? {
        let (diskCached, diskKey) = await promoteDiskCachedThumbnail(for: item, maxDimension: maxDimension)
        if let diskCached {
            return diskCached
        }
        guard let thumb = await localWorker.fetchThumbnail(for: item, maxDimension: maxDimension) else {
            return nil
        }
        await storeThumbnail(thumb, for: item, diskKey: diskKey, linkFolder: item.isImage || item.isVideo)
        return thumb
    }

    private func fetchRemoteVideoThumbnail(
        for item: MediaItem,
        expectedFolderID: String?,
        maxDimension: CGFloat
    ) async -> UIImage? {
        let (diskCached, diskKey) = await promoteDiskCachedThumbnail(for: item, maxDimension: maxDimension)
        if let diskCached {
            return diskCached
        }
        guard !Task.isCancelled else { return nil }

        // 1. If full video was already cached locally, extract frame directly from disk file
        if MediaCacheManager.shared.hasCachedVideo(for: item) {
            let localURL = MediaCacheManager.shared.localVideoURL(for: item)
            if let thumb = await MediaCacheManager.shared.generateVideoThumbnail(
                from: localURL,
                maxDimension: MediaCacheManager.standardThumbnailDimension
            ) {
                await storeThumbnail(thumb, for: item, diskKey: diskKey, linkFolder: true)
                return thumb
            }
        }

        // 2. Stream video frame on demand via AVAssetResourceLoader (reads front header + moov atom only!)
        // Debounce briefly so cells flying past during fast scroll are cancelled before hitting SMB
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled else { return nil }

        if let thumb = await streamVideoThumbnail(
            for: item,
            expectedFolderID: expectedFolderID,
            maxDimension: MediaCacheManager.standardThumbnailDimension
        ) {
            await storeThumbnail(thumb, for: item, diskKey: diskKey, linkFolder: true)
            return thumb
        }

        // 3. If streaming failed or was cancelled due to scrolling, do NOT cache a placeholder
        // This allows the cell to retry fetching the actual thumbnail when visible
        return nil
    }

    private func fetchRemotePhotoThumbnail(
        for item: MediaItem,
        expectedFolderID: String?,
        maxDimension: CGFloat
    ) async -> UIImage? {
        let (diskCached, _) = await promoteDiskCachedThumbnail(for: item, maxDimension: maxDimension)
        if let diskCached {
            return diskCached
        }

        // Debounce briefly (40ms for photos) to prevent network thrashing during fast scrolls
        try? await Task.sleep(for: .milliseconds(40))
        guard !Task.isCancelled else { return nil }

        guard let thumb = await worker.fetchThumbnail(for: item, expectedFolderID: expectedFolderID, maxDimension: maxDimension) else {
            return nil
        }
        await storeThumbnail(thumb, for: item, diskKey: nil, linkFolder: true)
        return thumb
    }
    
    // MARK: - Streaming Helpers
    
    /// Ensures a media item has a positive byte size populated, querying file attributes if missing.
    ///
    /// - Parameter item: The media item to validate.
    /// - Returns: The verified `MediaItem` with positive size metadata.
    public func resolveValidItem(for item: MediaItem) async -> MediaItem {
        guard item.size <= 0 else { return item }
        let realSize = await fetchFileSize(for: item)
        return realSize > 0 ? item.withSize(realSize) : item
    }

    /// Progressive video keyframe extractor over SMB using `FichierKit.SMBAVAssetResourceLoaderDelegate`.
    ///
    /// ### Algorithmic Details & Concurrency Control
    /// 1. Uses `videoThumbnailLimiter.withPermit` to cap simultaneous thumbnail extraction tasks (max 1),
    ///    preventing socket congestion on the SMB server.
    /// 2. Configures `SMBAVAssetResourceLoaderDelegate` with a 256 KB chunk size for efficient range-request header parsing.
    /// 3. Employs `AVAssetImageGenerator` with tight tolerances targeting a standardized 15.0s timestamp,
    ///    with fallbacks to `.zero` and 0.5s if the video is very short.
    /// 4. Races the extraction against a 12-second timeout inside a structured `TaskGroup`, immediately
    ///    cancelling underlying network requests and CGImage generation upon timeout or external cancellation.
    ///
    /// - Parameters:
    ///   - item: Video media item.
    ///   - expectedFolderID: Active folder identifier to avoid completing obsolete requests.
    ///   - maxDimension: Maximum bounding dimension for the thumbnail.
    /// - Returns: An extracted keyframe image, or `nil`.
    private func streamVideoThumbnail(for item: MediaItem, expectedFolderID: String?, maxDimension: CGFloat) async -> UIImage? {
        if Task.isCancelled { return nil }
        let sampleAttempt = await MainActor.run { self.thumbnailVersions[item.id, default: 0] }
        let preferVLC = await MainActor.run { VideoPlaybackStore.shared.preferredEngine(for: item) == .extended }
        
        return try? await videoThumbnailLimiter.withPermit { () -> UIImage? in
            guard !Task.isCancelled else { return nil }
            if let expectedFolderID, await self.activeFolderID != expectedFolderID {
                return nil
            }
            if let cached = self.memoryCachedThumbnail(for: item, maxDimension: maxDimension) {
                return cached
            }
            
            let validItem = await resolveValidItem(for: item)
            guard validItem.size > 0 else {
                return nil
            }
            
            guard let client = await worker.activeClient() else {
                return nil
            }
            
            let activeServer = await self.clientActor.activeServerConnection()
            let serverPassword = if let activeServer {
                await self.password(for: activeServer)
            } else {
                ""
            }

            return await SMBVideoThumbnailLoader.extractSMBFrame(
                client: client,
                server: activeServer,
                password: serverPassword,
                share: validItem.shareName,
                path: validItem.smbRelativePath,
                fileName: validItem.name,
                fileSize: validItem.size,
                maxDimension: maxDimension,
                itemID: item.id,
                sourceItem: validItem.asMediaSourceItem,
                sampleAttempt: sampleAttempt,
                preferVLC: preferVLC
            )
        }
    }
    
    // MARK: - PDF Document Thumbnail Streaming & Placeholders
    
    /// Progressive PDF document thumbnail generator with fast-path prefix reading and stylized placeholder fallbacks.
    ///
    /// ### Three-Tier Thumbnailing Strategy:
    /// 1. **Cache / Local Ingestion**: Checks RAM, persistent disk thumbnails, or local document cache.
    /// 2. **Fast-Path Prefix Read**: Reads the initial 1 MB prefix over SMB. For linearized (web-optimized) PDFs,
    ///    Page 1 is rendered and cached in ~200ms without transferring the remaining document.
    /// 3. **Bounded Ingestion or Stylized Cover**:
    ///    - If the document is $\le 12 \text{ MB}$, downloads via bounded concurrency limiter (max 1 concurrent operation)
    ///      with a strict 8-second timeout to prevent socket starvation.
    ///    - If the document exceeds $12 \text{ MB}$, or if download fails/times out, immediately generates an
    ///      elegant stylized vector PDF cover card with title and file size.
    ///
    /// - Parameters:
    ///   - item: The target PDF `MediaItem`.
    ///   - expectedFolderID: Active directory token to verify folder consistency.
    ///   - maxDimension: Maximum thumbnail bounding dimension.
    /// - Returns: A rendered cover `UIImage`, or `nil` if cancelled.
    #if !os(tvOS)
    private func fetchPDFThumbnail(for item: MediaItem, expectedFolderID: String?, maxDimension: CGFloat) async -> UIImage? {
        if Task.isCancelled { return nil }

        let memoryCacheKey = "\(item.id)_thumb" as NSString
        let diskKey = MediaCacheManager.shared.thumbnailKey(
            for: item,
            dimension: maxDimension
        )

        if let cached = await cachedOrLocalPDFThumbnail(
            for: item,
            maxDimension: maxDimension,
            memoryCacheKey: memoryCacheKey,
            diskKey: diskKey
        ) {
            return cached
        }

        // Debounce briefly (100ms) to cancel fast-scrolling cells before touching SMB
        try? await Task.sleep(for: .milliseconds(100))
        guard !Task.isCancelled else { return nil }
        if let expectedFolderID, self.activeFolderID != expectedFolderID {
            return nil
        }

        // Fast-Path Prefix Read (Linearized / Web-Optimized PDFs; worker already schedules disk save).
        if let fastThumb = await worker.fetchPDFPrefixThumbnail(for: item, maxDimension: maxDimension) {
            worker.cacheThumbnail(fastThumb, forKey: memoryCacheKey)
            return fastThumb
        }
        guard !Task.isCancelled else { return nil }

        // Size Ceiling & Concurrency Limiting: only attempt full download for documents <= 12 MB.
        let maxThumbnailDownloadBytes: Int64 = 12 * 1024 * 1024
        if item.size > 0 && item.size <= maxThumbnailDownloadBytes {
            if let thumb = await downloadBoundedPDFThumbnail(
                for: item,
                expectedFolderID: expectedFolderID,
                maxDimension: maxDimension,
                diskKey: diskKey
            ) {
                worker.cacheThumbnail(thumb, forKey: memoryCacheKey)
                Task(priority: .utility) {
                    await MediaCacheManager.shared.saveThumbnailAsync(thumb, for: diskKey)
                }
                return thumb
            }
        }
        return nil
    }

    private func cachedOrLocalPDFThumbnail(
        for item: MediaItem,
        maxDimension: CGFloat,
        memoryCacheKey: NSString,
        diskKey: String
    ) async -> UIImage? {
        if let diskCached = await MediaCacheManager.shared.getThumbnailAsync(for: diskKey) {
            worker.cacheThumbnail(diskCached, forKey: memoryCacheKey)
            return diskCached
        }

        if MediaCacheManager.shared.hasCachedDocument(for: item) {
            let localURL = MediaCacheManager.shared.localDocumentURL(for: item)
            if let thumb = MediaCacheManager.shared.generatePDFThumbnail(from: localURL, maxDimension: maxDimension) {
                worker.cacheThumbnail(thumb, forKey: memoryCacheKey)
                Task(priority: .utility) {
                    await MediaCacheManager.shared.saveThumbnailAsync(thumb, for: diskKey)
                }
                return thumb
            }
        }
        return nil
    }

    private func downloadBoundedPDFThumbnail(
        for item: MediaItem,
        expectedFolderID: String?,
        maxDimension: CGFloat,
        diskKey: String
    ) async -> UIImage? {
        try? await pdfThumbnailLimiter.withPermit { () -> UIImage? in
            guard !Task.isCancelled else { return nil }
            if let expectedFolderID, await self.activeFolderID != expectedFolderID {
                return nil
            }
            if let diskCached = await MediaCacheManager.shared.getThumbnailAsync(for: diskKey) {
                return diskCached
            }
            do {
                return try await withThrowingTaskGroup(of: UIImage?.self) { group in
                    group.addTask {
                        let localURL = try await self.worker.fetchDocumentURL(for: item)
                        return MediaCacheManager.shared.generatePDFThumbnail(from: localURL, maxDimension: maxDimension)
                    }
                    group.addTask {
                        try await Task.sleep(for: .seconds(8))
                        return nil
                    }
                    let result = (try await group.next()).flatMap { $0 }
                    group.cancelAll()
                    return result
                }
            } catch {
                return nil
            }
        }
    }
    
    // MARK: - On-the-Fly Thumbnail Upgrades
    
    /// Upgrades or creates the master thumbnail for a PDF document currently opened in the reader.
    ///
    /// Extracted directly from Page 1 of the parsed in-memory `PDFDocument`, saving network I/O
    /// and disk parsing overhead. Persists the rendered thumbnail to both RAM and disk caches,
    /// and notifies active gallery cells to update immediately.
    ///
    /// - Parameters:
    ///   - item: The target document `MediaItem`.
    ///   - document: The parsed `PDFDocument` currently displayed in the reader.
    public func upgradePDFThumbnail(for item: MediaItem, from document: PDFDocument) async {
        let maxDimension = MediaCacheManager.standardThumbnailDimension
        let diskKey = MediaCacheManager.shared.thumbnailKey(
            for: item,
            dimension: maxDimension
        )
        let memoryCacheKey = "\(item.id)_thumb" as NSString
        
        // Render first page directly from in-memory document
        guard let thumb = MediaCacheManager.shared.generatePDFThumbnail(from: document, maxDimension: maxDimension) else {
            return
        }
        
        // Store in RAM immediately and persist to disk in background.
        worker.cacheThumbnail(thumb, forKey: memoryCacheKey)
        Task(priority: .utility) {
            await MediaCacheManager.shared.saveThumbnailAsync(thumb, for: diskKey)
        }
        
        // Trigger SwiftUI observation update for this item only
        bumpThumbnailVersion(for: item.id)
    }
    #else
    private func fetchPDFThumbnail(for item: MediaItem, expectedFolderID: String?, maxDimension: CGFloat) async -> UIImage? {
        nil
    }
    #endif
    
    /// Downloads the full-resolution image for a media item from the active backend.
    ///
    /// - Parameter item: The media item to download.
    /// - Returns: The full-resolution `UIImage`, or `nil` if cancelled or failed.
    nonisolated public func downloadImage(for item: MediaItem) async -> UIImage? {
        if Task.isCancelled || item.isVideo { return nil }
        if item.phAssetIdentifier != nil {
            return await photosWorker.fetchImage(for: item)
        }
        if item.localURL != nil {
            return await localWorker.fetchImage(for: item)
        }
        return await worker.fetchFullImage(for: item)
    }
    
    /// Queries the byte size of a media item from its respective storage backend.
    ///
    /// - Parameter item: The media item to inspect.
    /// - Returns: Size in bytes, or `0` if undetermined.
    nonisolated public func fetchFileSize(for item: MediaItem) async -> Int64 {
        if item.phAssetIdentifier != nil {
            return await photosWorker.fetchFileSize(for: item)
        }
        if item.localURL != nil {
            return await localWorker.fetchFileSize(for: item)
        }
        return await worker.fetchFileSize(for: item)
    }
    
    /// Fetches parsed EXIF and camera metadata for an image without decoding pixel buffers.
    ///
    /// - Parameter item: The media item to inspect.
    /// - Returns: Parsed `PictureEXIFData`, or `nil` if unavailable.
    nonisolated public func fetchMetadata(for item: MediaItem) async -> PictureEXIFData? {
        if Task.isCancelled { return nil }
        if item.phAssetIdentifier != nil {
            return await photosWorker.fetchMetadata(for: item)
        }
        if item.localURL != nil {
            return await localWorker.fetchMetadata(for: item)
        }
        return await worker.fetchMetadata(for: item)
    }
    
    // MARK: - Video Support & Disk Cache (Tier 3)
    
    /// Fetches a specific byte range of a media file over SMB.
    ///
    /// - Parameters:
    ///   - item: The media item being streamed.
    ///   - offset: Starting byte position.
    ///   - length: Requested number of bytes.
    /// - Returns: The retrieved byte chunk.
    nonisolated public func fetchMediaRange(for item: MediaItem, offset: Int64, length: Int) async throws -> Data {
        try await worker.fetchMediaRange(for: item, offset: offset, length: length)
    }
    
    /// Resolves or downloads the playable local or sandbox file URL for a video asset.
    ///
    /// - Parameters:
    ///   - item: Target video media item.
    ///   - progress: Optional progress reporting callback (`Sendable`).
    /// - Returns: Local file `URL` ready for AVPlayer playback.
    public func fetchVideoURL(for item: MediaItem, progress: (@Sendable (Int64, Int64) -> Void)? = nil) async throws -> URL {
        if item.phAssetIdentifier != nil {
            return try await photosWorker.fetchVideoURL(for: item)
        }
        if let localURL = item.localURL {
            return localURL
        }
        return try await worker.fetchVideoURL(for: item, progress: progress)
    }
    
    /// Resolves or downloads the local file URL for a PDF document asset.
    ///
    /// - Parameters:
    ///   - item: Target document media item.
    ///   - progress: Optional progress reporting callback (`Sendable`).
    /// - Returns: Local file `URL` ready for PDFKit rendering.
    public func fetchDocumentURL(for item: MediaItem, progress: (@Sendable (Int64, Int64) -> Void)? = nil) async throws -> URL {
        if let localURL = item.localURL {
            return localURL
        }
        return try await worker.fetchDocumentURL(for: item, progress: progress)
    }
    
    /// Downloads or resolves the local on-disk file URL for any media item with progress reporting.
    ///
    /// - Parameters:
    ///   - item: Target media item.
    ///   - progress: Optional progress reporting callback (`Sendable`).
    /// - Returns: Local file `URL` ready for sharing, exporting, or offline viewing.
    public func downloadItemToFile(for item: MediaItem, progress: (@Sendable (Int64, Int64) -> Void)? = nil) async throws -> URL {
        if item.phAssetIdentifier != nil {
            return try await photosWorker.fetchVideoURL(for: item)
        }
        if let localURL = item.localURL {
            progress?(item.size, item.size)
            return localURL
        }
        return try await worker.downloadItemToFile(for: item, progress: progress)
    }
    
    /// Queries `MediaCacheManager` and updates `mediaCacheSize` on the `@MainActor`.
    public func refreshMediaCacheSize() async {
        mediaCacheSize = await MediaCacheManager.shared.formattedCacheSize()
    }
    
    /// Cancels any active background thumbnail pre-generation task.
    public func cancelBackgroundThumbnailPrefetch() {
        backgroundThumbnailTask?.cancel()
        backgroundThumbnailTask = nil
    }

    /// Schedules low-priority background thumbnail generation for offscreen items in the active folder
    /// once scrolling is idle and all visible thumbnail loads have completed.
    public func scheduleBackgroundThumbnailPrefetch() {
        cancelBackgroundThumbnailPrefetch()
        let items = pictures.filter { !$0.isDirectory && !$0.isPDF }
        guard !items.isEmpty, let expectedFolderID = activeFolderID else { return }

        backgroundThumbnailTask = Task(priority: .background) { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, !Task.isCancelled else { return }

            #if DEBUG
            var processedCount = 0
            var skippedCount = 0
            logi("[BGThumb] started total=\(items.count)")
            #endif

            for item in items {
                guard !Task.isCancelled, self.activeFolderID == expectedFolderID else {
                    #if DEBUG
                    logi("[BGThumb] cancelled processed=\(processedCount) skipped=\(skippedCount)")
                    #endif
                    return
                }

                let diskKey = MediaCacheManager.shared.thumbnailKey(for: item)
                if await self.isThumbnailCached(for: item, diskKey: diskKey) {
                    #if DEBUG
                    skippedCount += 1
                    #endif
                    continue
                }

                await ThumbnailPrefetchCoordinator.shared.waitUntilIdleForBackground()
                guard !Task.isCancelled, self.activeFolderID == expectedFolderID else {
                    #if DEBUG
                    logi("[BGThumb] cancelled processed=\(processedCount) skipped=\(skippedCount)")
                    #endif
                    return
                }

                if await self.isThumbnailCached(for: item, diskKey: diskKey) {
                    #if DEBUG
                    skippedCount += 1
                    #endif
                    continue
                }

                #if DEBUG
                logi("[BGThumb] generating #\(processedCount + 1) (skipped=\(skippedCount)/\(items.count))")
                #endif
                let thumb = await self.downloadThumbnail(for: item, maxDimension: MediaCacheManager.standardThumbnailDimension)
                #if DEBUG
                processedCount += 1
                logi("[BGThumb] generated #\(processedCount) success=\(thumb != nil) (skipped=\(skippedCount)/\(items.count))")
                #endif
                try? await Task.sleep(for: .milliseconds(50))
            }

            #if DEBUG
            logi("[BGThumb] finished processed=\(processedCount) skipped=\(skippedCount) total=\(items.count)")
            #endif
        }
    }

    private func isThumbnailCached(for item: MediaItem, diskKey: String) async -> Bool {
        if memoryCachedThumbnail(for: item, maxDimension: MediaCacheManager.standardThumbnailDimension) != nil {
            return true
        }
        guard !Task.isCancelled else { return false }
        return await Task.detached(priority: .utility) {
            guard !Task.isCancelled else { return false }
            return MediaCacheManager.shared.hasThumbnail(for: diskKey)
        }.value
    }

    /// Purges all cached thumbnails and downloads from both RAM and disk caches.
    public func clearMediaCache() {
        cancelBackgroundThumbnailPrefetch()
        Task {
            await MediaCacheManager.shared.clearAllCacheAsync()
            await worker.clearMemoryCache()
            await refreshMediaCacheSize()
        }
    }
    
    /// Clears both memory and persistent disk thumbnail caches for all items in the currently loaded folder.
    @MainActor
    public func invalidateCurrentFolderThumbnails() async {
        cancelBackgroundThumbnailPrefetch()
        let items = pictures
        guard !items.isEmpty else { return }
        
        await MediaCacheManager.shared.invalidateThumbnailCache(for: items)
        
        let ids = items.map(\.id)
        await worker.removeThumbnailsFromMemory(for: ids)
        for id in ids {
            bumpThumbnailVersion(for: id)
        }
        
        await refreshMediaCacheSize()
    }
    
    /// Clears both memory and persistent disk thumbnail cache for a specific media item and notifies observers to reload it.
    @MainActor
    public func invalidateThumbnail(for item: MediaItem) async {
        await MediaCacheManager.shared.invalidateThumbnailCache(for: [item])
        await worker.removeThumbnailsFromMemory(for: [item.id])
        bumpThumbnailVersion(for: item.id)
    }
}
