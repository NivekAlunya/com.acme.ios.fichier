//
//  MediaCacheManager+MediaItem.swift
//  fichier
//

import Foundation
import FichierKit

nonisolated extension MediaCacheManager {
    
    /// Resolves the canonical on-disk cached video URL for a media item.
    ///
    /// - Parameter item: The video `MediaItem`.
    /// - Returns: A file URL within `SMBVideos`.
    public func localVideoURL(for item: MediaItem) -> URL {
        localVideoURL(
            shareName: item.shareName,
            path: item.path,
            filename: item.name,
            connectionID: item.connectionID
        )
    }
    
    /// Asynchronously migrates legacy unscoped video caches to the scoped canonical path.
    public func migrateLegacyVideoIfNeeded(for item: MediaItem) async {
        await migrateLegacyVideoIfNeeded(
            shareName: item.shareName,
            path: item.path,
            filename: item.name,
            connectionID: item.connectionID
        )
    }
    
    /// Checks whether a full video file is currently cached and complete on local disk.
    public func hasCachedVideo(for item: MediaItem) -> Bool {
        hasCachedVideo(
            shareName: item.shareName,
            path: item.path,
            filename: item.name,
            connectionID: item.connectionID
        )
    }
    
    /// Resolves the on-disk file URL for a cached PDF document.
    public func localDocumentURL(for item: MediaItem) -> URL {
        localDocumentURL(
            shareName: item.shareName,
            path: item.path,
            filename: item.name,
            connectionID: item.connectionID
        )
    }
    
    /// Checks whether a complete copy of a document is cached on disk.
    public func hasCachedDocument(for item: MediaItem) -> Bool {
        hasCachedDocument(
            shareName: item.shareName,
            path: item.path,
            filename: item.name,
            connectionID: item.connectionID
        )
    }
    
    /// Asynchronously invalidates disk thumbnail and cached document copies on `MediaDiskCacheActor`.
    ///
    /// - Parameter items: The collection of `MediaItem` assets to purge from disk caches.
    public func invalidateThumbnailCache(for items: [MediaItem]) async {
        let targets = collectThumbnailURLsToRemove(for: items)
        await diskActor.removeFiles(at: targets)
    }

    /// Canonical cache sub-path for an item's thumbnail.
    ///
    /// In `DEBUG` builds, appends a versioned video suffix so thumbnail-extraction
    /// experiments invalidate local caches without affecting release caches.
    nonisolated public static func thumbnailCacheSubPath(for path: String, isVideo: Bool) -> String {
        guard isVideo else { return path }
        #if DEBUG
        return "\(path)_vidstream_v14"
        #else
        return path
        #endif
    }

    /// Resolves the thumbnail cache key for a `MediaItem`, using its metadata fingerprint when available.
    public func thumbnailKey(
        for item: MediaItem,
        dimension: CGFloat = MediaCacheManager.standardThumbnailDimension
    ) -> String {
        let subPath = Self.thumbnailCacheSubPath(for: item.path, isVideo: item.isVideo)
        return thumbnailKey(
            for: item.shareName,
            path: subPath,
            name: item.name,
            size: item.size,
            modifiedDate: item.modifiedDate,
            isVideo: item.isVideo,
            dimension: dimension,
            connectionID: item.connectionID
        )
    }

    /// Asynchronously migrates thumbnail, video, and document disk caches when an item is renamed.
    ///
    /// - Parameters:
    ///   - source: Original `MediaItem` before rename.
    ///   - destination: Mutated `MediaItem` after rename.
    public func migrateThumbnailCache(from source: MediaItem, to destination: MediaItem) async {
        let sourceKey = thumbnailKey(for: source)
        let destKey = thumbnailKey(for: destination)

        let sourceURL = thumbnailsDirectory.appendingPathComponent("\(sourceKey).\(Self.thumbnailFileExtension)")
        let destURL = thumbnailsDirectory.appendingPathComponent("\(destKey).\(Self.thumbnailFileExtension)")
        await diskActor.migrateFile(from: sourceURL, to: destURL)

        if source.isPDF {
            let sourceDocURL = localDocumentURL(for: source)
            let destDocURL = localDocumentURL(for: destination)
            await diskActor.migrateFile(from: sourceDocURL, to: destDocURL)
        }

        if source.isVideo {
            let sourceVideoURL = localVideoURL(for: source)
            let destVideoURL = localVideoURL(for: destination)
            await diskActor.migrateFile(from: sourceVideoURL, to: destVideoURL)
        }
    }

    /// Dispatches invalidation of disk thumbnail and cached document copies to `MediaDiskCacheActor`.
    ///
    /// - Parameter items: The collection of `MediaItem` assets to purge from disk caches.
    public func invalidateThumbnailCache(for items: [MediaItem]) {
        let targets = collectThumbnailURLsToRemove(for: items)
        Task(priority: .utility) { [diskActor] in
            await diskActor.removeFiles(at: targets)
        }
    }
    
    private func collectThumbnailURLsToRemove(for items: [MediaItem]) -> [URL] {
        items.flatMap { item -> [URL] in
            let subPath = Self.thumbnailCacheSubPath(for: item.path, isVideo: item.isVideo)
            var urls = thumbnailURLs(
                for: item.shareName,
                path: subPath,
                name: item.name,
                size: item.size,
                modifiedDate: item.modifiedDate,
                isVideo: item.isVideo,
                connectionID: item.connectionID
            )
            if item.isPDF {
                urls.append(localDocumentURL(for: item))
            }
            return urls
        }
    }
}
