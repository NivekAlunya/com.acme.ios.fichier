//
//  FolderCoverImageResolver.swift
//  fichier
//
//

import Foundation
import UIKit
import FichierKit

/// Actor-isolated service that searches the folder where an audio file is nested for a cover image.
public actor FolderCoverImageResolver {
    public static let shared = FolderCoverImageResolver()

    private static let maxCacheEntries = 256
    private var coverItemCache: [String: MediaItem] = [:]
    private var cacheOrder: [String] = []

    public init() {}

    /// Clears all cached folder cover lookups.
    public func clearCache() {
        coverItemCache.removeAll()
        cacheOrder.removeAll()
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
        let candidateImages = await discoverSiblingImages(
            for: audioItem,
            parentPath: parentPath,
            in: manager,
            siblingItems: siblingItems
        )

        let sourceCandidates = candidateImages.map(\.asMediaSourceItem)
        guard let matchedSource = FolderCoverImageMatcher.selectCoverItem(
            forAudioFileName: audioItem.name,
            from: sourceCandidates
        ),
        let matchedItem = candidateImages.first(where: { $0.id == matchedSource.id }) else {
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
            return full
        }
        return await manager.downloadThumbnail(for: coverItem, maxDimension: maxDimension)
    }

    // MARK: - Private Helpers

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
    ) async -> [MediaItem] {
        // 1. Check caller-supplied sibling items from the same folder
        let providedImages = filterImages(from: siblingItems, matchingParentPath: parentPath, shareName: audioItem.shareName, locationID: audioItem.locationID)
        if !providedImages.isEmpty {
            return providedImages
        }

        // 2. Check active folder items in StorageLocationManager if already loaded
        let activeItems = await MainActor.run { manager.pictures }
        let activeImages = filterImages(from: activeItems, matchingParentPath: parentPath, shareName: audioItem.shareName, locationID: audioItem.locationID)
        if !activeImages.isEmpty {
            return activeImages
        }

        // 3. Query local filesystem directly
        if let localURL = audioItem.localURL {
            let folderURL = localURL.deletingLastPathComponent()
            return listLocalImages(in: folderURL, baseItem: audioItem)
        }

        // 4. Query remote SMB folder directly
        guard let client = await manager.clientActor.activeClient() else {
            return []
        }

        do {
            let entries = try await client.listDirectory(share: audioItem.shareName, path: parentPath)
            return entries.compactMap { sourceItem -> MediaItem? in
                guard sourceItem.type == .image else { return nil }
                return MediaItem(
                    sourceItem: sourceItem,
                    locationID: audioItem.locationID,
                    rootName: audioItem.rootName
                )
            }
        } catch {
            return []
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
