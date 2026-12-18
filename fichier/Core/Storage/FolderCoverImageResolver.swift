//
//  FolderCoverImageResolver.swift
//  fichier
//
//

import Foundation
import UIKit
import Wappn
import FichierKit

/// Actor-isolated service that searches the folder where an audio file is nested for a cover image.
public actor FolderCoverImageResolver {
    public static let shared = FolderCoverImageResolver()

    private static let maxCacheEntries = 256
    private static let negativeCacheTTL: TimeInterval = 30
    private var coverItemCache: [String: MediaItem] = [:]
    private var cacheOrder: [String] = []
    private var folderNegativeCache: [String: Date] = [:]

    public init() {}

    /// Clears all cached folder cover lookups.
    public func clearCache() {
        coverItemCache.removeAll()
        cacheOrder.removeAll()
        folderNegativeCache.removeAll()
    }

    /// Resolves the best cover image `MediaItem` in the same folder as `audioItem`.
    public func resolveCoverItem(
        for audioItem: MediaItem,
        in manager: StorageLocationManager,
        siblingItems: [MediaItem] = []
    ) async -> MediaItem? {
        let cacheKey = makeCacheKey(for: audioItem)
        if let cachedItem = coverItemCache[cacheKey] {
            return cachedItem
        }

        let parentPath = parentFolderPath(for: audioItem)
        let folderKey = makeFolderCacheKey(for: audioItem, parentPath: parentPath)
        if let expiresAt = folderNegativeCache[folderKey] {
            if expiresAt > Date() {
                return nil
            }
            folderNegativeCache.removeValue(forKey: folderKey)
        }

        let discovery = await discoverSiblingImages(
            for: audioItem,
            parentPath: parentPath,
            in: manager,
            siblingItems: siblingItems
        )

        let sourceCandidates = discovery.images.map(\.asMediaSourceItem)
        guard let matchedSource = FolderCoverImageMatcher.selectCoverItem(
            forAudioFileName: audioItem.name,
            from: sourceCandidates
        ),
        let matchedItem = discovery.images.first(where: { $0.id == matchedSource.id }) else {
            if discovery.isAuthoritative && discovery.images.isEmpty {
                storeNegativeFolderEntry(forKey: folderKey)
            }
            return nil
        }

        storeCachedCoverItem(matchedItem, forKey: cacheKey)
        return matchedItem
    }

    /// Resolves and loads the cover `UIImage` for `audioItem` from its nesting folder.
    public func resolveCoverImage(
        for audioItem: MediaItem,
        in manager: StorageLocationManager,
        siblingItems: [MediaItem] = [],
        maxDimension: CGFloat = 1024
    ) async -> UIImage? {
        guard let coverItem = await resolveCoverItem(
            for: audioItem,
            in: manager,
            siblingItems: siblingItems
        ) else {
            return nil
        }

        if maxDimension <= 320 {
            return await manager.downloadThumbnail(for: coverItem, maxDimension: maxDimension)
        }
        if let full = await manager.downloadImage(for: coverItem) {
            return downsampleImageIfNeeded(full, maxDimension: maxDimension)
        }
        return await manager.downloadThumbnail(for: coverItem, maxDimension: maxDimension)
    }

    // MARK: - Private Helpers

    private func downsampleImageIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let maxSide = max(image.size.width, image.size.height)
        guard maxDimension > 0, maxSide > maxDimension else {
            return image
        }
        let scale = maxDimension / maxSide
        let targetSize = CGSize(
            width: max(1, (image.size.width * scale).rounded(.down)),
            height: max(1, (image.size.height * scale).rounded(.down))
        )
        return image.preparingThumbnail(of: targetSize) ?? image
    }

    private func storeNegativeFolderEntry(forKey key: String) {
        folderNegativeCache[key] = Date().addingTimeInterval(Self.negativeCacheTTL)
        if folderNegativeCache.count > Self.maxCacheEntries {
            let now = Date()
            folderNegativeCache = folderNegativeCache.filter { $0.value > now }
            if folderNegativeCache.count > Self.maxCacheEntries, let oldestKey = folderNegativeCache.keys.first {
                folderNegativeCache.removeValue(forKey: oldestKey)
            }
        }
    }

    private func makeFolderCacheKey(for audioItem: MediaItem, parentPath: String) -> String {
        "\(audioItem.locationID)|\(audioItem.shareName)::\(parentPath)"
    }

    private func storeCachedCoverItem(_ item: MediaItem, forKey key: String) {
        if coverItemCache[key] == nil {
            cacheOrder.append(key)
        }
        coverItemCache[key] = item
        while cacheOrder.count > Self.maxCacheEntries {
            let evictedKey = cacheOrder.removeFirst()
            coverItemCache.removeValue(forKey: evictedKey)
        }
    }

    private func makeCacheKey(for audioItem: MediaItem) -> String {
        let parent = parentFolderPath(for: audioItem)
        let stem = ((audioItem.name as NSString).deletingPathExtension).lowercased()
        return "\(audioItem.locationID)|\(audioItem.shareName)::\(parent)#\(stem)"
    }

    private func parentFolderPath(for item: MediaItem) -> String {
        if let localURL = item.localURL {
            return localURL.deletingLastPathComponent().standardizedFileURL.path
        }
        let clean = item.smbRelativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let parent = (clean as NSString).deletingLastPathComponent
        return parent == "." ? "" : parent
    }

    private func discoverSiblingImages(
        for audioItem: MediaItem,
        parentPath: String,
        in manager: StorageLocationManager,
        siblingItems: [MediaItem]
    ) async -> (images: [MediaItem], isAuthoritative: Bool) {
        // 1. Check caller-supplied sibling items if they already contain a stem or preferred cover match
        let providedImages = filterImages(from: siblingItems, matchingParentPath: parentPath, shareName: audioItem.shareName, locationID: audioItem.locationID)
        if hasExactOrPreferredCover(for: audioItem.name, in: providedImages) {
            return (providedImages, true)
        }

        // 2. Check active folder items in StorageLocationManager if they already contain a stem or preferred cover match
        let activeItems = await MainActor.run { manager.pictures }
        let activeImages = filterImages(from: activeItems, matchingParentPath: parentPath, shareName: audioItem.shareName, locationID: audioItem.locationID)
        if hasExactOrPreferredCover(for: audioItem.name, in: activeImages) {
            return (activeImages, true)
        }

        let fallbackImages = providedImages.isEmpty ? activeImages : providedImages

        // 3. Query local filesystem directly
        if let localURL = audioItem.localURL {
            let folderURL = localURL.deletingLastPathComponent()
            let localImages = listLocalImages(in: folderURL, baseItem: audioItem)
            return (localImages.isEmpty ? fallbackImages : localImages, true)
        }

        // 4. Query remote SMB folder directly
        guard let client = await manager.clientActor.activeClient() else {
            return (fallbackImages, false)
        }

        do {
            let entries = try await client.listDirectory(share: audioItem.shareName, path: parentPath)
            let remoteImages = entries.compactMap { sourceItem -> MediaItem? in
                guard sourceItem.type == .image else { return nil }
                return MediaItem(
                    sourceItem: sourceItem,
                    locationID: audioItem.locationID,
                    rootName: audioItem.rootName
                )
            }
            return (remoteImages, true)
        } catch {
            logw("Failed to list SMB folder for cover art lookup")
            return (fallbackImages, false)
        }
    }

    private func hasExactOrPreferredCover(for audioFileName: String, in images: [MediaItem]) -> Bool {
        guard !images.isEmpty else { return false }
        let audioStem = ((audioFileName as NSString).lastPathComponent as NSString)
            .deletingPathExtension
            .lowercased()
        let preferred = Set(FolderCoverImageMatcher.preferredCoverStems)
        return images.contains { item in
            let stem = (item.name as NSString).deletingPathExtension.lowercased()
            return (!audioStem.isEmpty && stem == audioStem) || preferred.contains(stem)
        }
    }

    private func filterImages(
        from items: [MediaItem],
        matchingParentPath parentPath: String,
        shareName: String,
        locationID: String
    ) -> [MediaItem] {
        items.filter { candidate in
            guard !candidate.isDirectory,
                  candidate.isImage,
                  candidate.locationID == locationID,
                  candidate.shareName == shareName else {
                return false
            }
            return parentFolderPath(for: candidate) == parentPath
        }
    }

    private func listLocalImages(in folderURL: URL, baseItem: MediaItem) -> [MediaItem] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .nameKey, .fileSizeKey, .contentModificationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let parentRelPath = (baseItem.path as NSString).deletingLastPathComponent
        return urls.compactMap { url -> MediaItem? in
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isDirectory != true else { return nil }
            let ext = url.pathExtension.lowercased()
            guard SupportedMediaTypes.isImage(extension: ext) else { return nil }
            let name = values?.name ?? url.lastPathComponent
            let relPath = (parentRelPath.isEmpty || parentRelPath == ".") ? name : "\(parentRelPath)/\(name)"
            return MediaItem(
                locationID: baseItem.locationID,
                name: name,
                rootName: baseItem.rootName,
                path: relPath,
                isDirectory: false,
                size: Int64(values?.fileSize ?? 0),
                modifiedDate: values?.contentModificationDate,
                localURL: url
            )
        }
    }
}
