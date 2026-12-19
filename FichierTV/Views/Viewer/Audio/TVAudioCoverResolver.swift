//
//  TVAudioCoverResolver.swift
//  FichierTV
//

import UIKit
import FichierKit

/// Actor-isolated cover image resolver for tvOS audio tracks, matching iOS `FolderCoverImageResolver`
/// using `FichierKit.FolderCoverImageMatcher` and `SMBImageLoader` / `PhotoThumbnailLoader`.
public actor TVAudioCoverResolver {
    public static let shared = TVAudioCoverResolver()

    private static let maxCacheEntries = 256
    private static let negativeCacheTTL: TimeInterval = 30
    private var coverItemCache: [String: MediaSourceItem] = [:]
    private var cacheOrder: [String] = []
    private var folderNegativeCache: [String: Date] = [:]

    public init() {}

    /// Clears all cached cover lookups.
    public func clearCache() {
        coverItemCache.removeAll()
        cacheOrder.removeAll()
        folderNegativeCache.removeAll()
    }

    /// Resolves and loads the downsampled cover image for `audioItem` from its nesting folder.
    public func resolveCoverImage(
        for audioItem: MediaSourceItem,
        siblingItems: [MediaSourceItem] = [],
        targetSize: CGSize = CGSize(width: 420, height: 560),
        resolver: any MediaSourceResolverProtocol = DefaultMediaSourceResolver.shared
    ) async -> UIImage? {
        guard let coverItem = await resolveCoverItem(
            for: audioItem,
            siblingItems: siblingItems,
            resolver: resolver
        ) else {
            return nil
        }

        let maxDim = max(targetSize.width, targetSize.height)
        if let phID = coverItem.phAssetIdentifier {
            if maxDim <= 560 {
                return await PhotoThumbnailLoader.shared.loadThumbnail(for: phID, targetSize: targetSize)
            }
            return await PhotoFullImageLoader.shared.loadFullImage(for: phID, maxDimension: maxDim)
        }

        if let localURL = coverItem.localURL, localURL.isFileURL {
            return await SMBImageLoader.shared.loadLocalThumbnail(url: localURL, targetSize: targetSize)
        }

        guard let sourceID = coverItem.sourceID,
              let share = coverItem.smbShare,
              let path = coverItem.smbPath else {
            return nil
        }

        if maxDim <= 560 {
            return await SMBImageLoader.shared.loadThumbnail(
                sourceID: sourceID,
                share: share,
                path: path,
                fileName: coverItem.name,
                fileSize: coverItem.size,
                modifiedDate: coverItem.modifiedDate,
                targetSize: targetSize,
                resolver: resolver
            )
        }
        return await SMBImageLoader.shared.loadFullImage(
            sourceID: sourceID,
            share: share,
            path: path,
            maxDimension: maxDim,
            resolver: resolver
        )
    }

    private func resolveCoverItem(
        for audioItem: MediaSourceItem,
        siblingItems: [MediaSourceItem],
        resolver: any MediaSourceResolverProtocol
    ) async -> MediaSourceItem? {
        let cacheKey = makeCacheKey(for: audioItem)
        if let cached = coverItemCache[cacheKey] {
            return cached
        }

        let folderKey = makeFolderCacheKey(for: audioItem)
        if let expiresAt = folderNegativeCache[folderKey] {
            if expiresAt > Date() {
                return nil
            }
            folderNegativeCache.removeValue(forKey: folderKey)
        }

        let candidates = siblingItems.filter { $0.type == .image }
        let matched: MediaSourceItem?
        if !candidates.isEmpty {
            matched = FolderCoverImageMatcher.selectCoverItem(
                forAudioFileName: audioItem.name,
                from: candidates
            )
        } else if let sourceID = audioItem.sourceID,
                  let source = await resolver.resolve(sourceID: sourceID) {
            let parentItem = makeParentFolderItem(for: audioItem)
            let page = try? await source.fetchItems(
                in: parentItem,
                sortBy: .name,
                order: .ascending,
                page: 0,
                pageSize: 100
            )
            let fetchedImages = (page ?? []).filter { $0.type == .image }
            if let cachedAfterAwait = coverItemCache[cacheKey] {
                return cachedAfterAwait
            }
            if fetchedImages.isEmpty {
                storeNegativeFolderEntry(forKey: folderKey)
            }
            matched = FolderCoverImageMatcher.selectCoverItem(
                forAudioFileName: audioItem.name,
                from: fetchedImages
            )
        } else {
            matched = nil
        }

        guard let matched else { return nil }
        storeCachedCoverItem(matched, forKey: cacheKey)
        return matched
    }

    private func makeParentFolderItem(for audioItem: MediaSourceItem) -> MediaSourceItem? {
        let rawPath = audioItem.smbPath ?? audioItem.path
        let parentPath = (rawPath as NSString).deletingLastPathComponent
        let cleanParent = (parentPath == "." || parentPath == "/") ? "" : parentPath
        guard let share = audioItem.smbShare else { return nil }
        return MediaSourceItem(
            id: "\(audioItem.sourceID ?? "")|\(share)|\(cleanParent)",
            name: (cleanParent as NSString).lastPathComponent,
            path: cleanParent,
            type: .folder,
            sourceID: audioItem.sourceID,
            smbShare: share,
            smbPath: cleanParent
        )
    }

    private func makeCacheKey(for item: MediaSourceItem) -> String {
        "\(item.sourceID ?? "")|\(item.smbShare ?? "")|\(item.smbPath ?? item.path)"
    }

    private func makeFolderCacheKey(for item: MediaSourceItem) -> String {
        let rawPath = item.smbPath ?? item.path
        let parent = (rawPath as NSString).deletingLastPathComponent
        return "\(item.sourceID ?? "")|\(item.smbShare ?? "")|\(parent)"
    }

    private func storeCachedCoverItem(_ item: MediaSourceItem, forKey key: String) {
        coverItemCache[key] = item
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        while coverItemCache.count > Self.maxCacheEntries, let evicted = cacheOrder.first {
            cacheOrder.removeFirst()
            coverItemCache.removeValue(forKey: evicted)
        }
    }

    private func storeNegativeFolderEntry(forKey key: String) {
        folderNegativeCache[key] = Date().addingTimeInterval(Self.negativeCacheTTL)
    }
}
