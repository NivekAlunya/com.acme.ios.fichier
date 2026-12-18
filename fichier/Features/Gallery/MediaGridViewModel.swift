//
//  MediaGridViewModel.swift
//  fichier
//

import Foundation
import Observation
import SwiftUI
import Wappn
import FichierKit

/// ViewModel managing search, filtering, sorting, selection, batch operations,
/// and file management state for ``MediaGridView``.
@Observable
@MainActor
final class MediaGridViewModel {
    // MARK: - Dependencies

    let manager: StorageLocationManager
    let folder: MediaItem?
    private let favoritesManager: any FavoritesManagerProtocol
    private let playbackStore: VideoPlaybackStore

    // MARK: - Bound Folder Contents

    var folders: [MediaItem] = []
    var pictures: [MediaItem] = []

    // MARK: - Search & Filter State

    var searchText = ""
    var favoriteFilter: FavoriteFilter = .all
    var mediaFilter: MediaFilter = .all
    var watchFilter: VideoWatchFilter = .all

    // MARK: - Selection & Batch Processing State

    var isSelectionMode = false
    var selectedItems: Set<MediaItem> = []
    var isBatchProcessing = false
    var batchProgressMessage: String?
    var batchStatusToast: String?
    var batchTask: Task<Void, Never>?
    var toastTask: Task<Void, Never>?
    var shareSheetItems: [Any]?

    // MARK: - Sheet & File Management State

    var isShowingNewFolderAlert = false
    var newFolderName = ""
    var itemToRename: MediaItem?
    var renameText = ""
    var itemsPendingMove: [MediaItem]?
    var itemsPendingDelete: [MediaItem]?
    var itemsPendingFileExport: [URL]?
    var pendingDownloadConfirmation: PendingDownloadConfirmation?
    var fileOpErrorMessage: String?
    var thumbnailReloadToken = UUID()

    // MARK: - Initialization

    init(
        manager: StorageLocationManager,
        folder: MediaItem? = nil,
        favoritesManager: any FavoritesManagerProtocol = FavoritesManager.shared,
        playbackStore: VideoPlaybackStore = .shared
    ) {
        self.manager = manager
        self.folder = folder
        self.favoritesManager = favoritesManager
        self.playbackStore = playbackStore
        if let folder,
           manager.selectedFolder?.id == folder.id,
           manager.loadedFolderID == folder.id,
           !manager.isLoading {
            self.folders = manager.currentFolders
            self.pictures = manager.pictures
        }
    }

    // MARK: - Directory Identification

    var currentDirectoryID: String {
        folder?.id ?? manager.selectedFolder?.id ?? "root"
    }

    var isActiveFolder: Bool {
        guard let folder else { return true }
        return manager.selectedFolder?.id == folder.id
    }

    func syncFromManagerIfActive() {
        guard let folder else { return }
        guard manager.selectedFolder?.id == folder.id,
              manager.loadedFolderID == folder.id,
              !manager.isLoading else {
            return
        }
        folders = manager.currentFolders
        pictures = manager.pictures
    }

    // MARK: - Filtered and Sorted Data Pipeline

    func filterAndSortData(sortOption: SortOption) -> (folders: [MediaItem], pictures: [MediaItem]) {
        let sourceFolders = folder == nil ? manager.currentFolders : folders
        let sourcePictures = folder == nil ? manager.pictures : pictures
        let listFolders = searchText.isEmpty ? sourceFolders : sourceFolders.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
        let sortedFolders = sortItems(listFolders, by: sortOption)

        let listPictures = sourcePictures.filter { matchesPictureFilters($0) }
        let sortedPictures = sortItems(listPictures, by: sortOption)
        return (sortedFolders, sortedPictures)
    }

    private func matchesPictureFilters(_ item: MediaItem) -> Bool {
        if !searchText.isEmpty, !item.name.localizedCaseInsensitiveContains(searchText) {
            return false
        }
        return matchesFavoriteFilter(item)
            && matchesMediaFilter(item)
            && matchesWatchFilter(item)
    }

    private func matchesFavoriteFilter(_ item: MediaItem) -> Bool {
        switch favoriteFilter {
        case .all: return true
        case .favorites: return favoritesManager.isFavorite(id: item.id)
        case .notFavorites: return !favoritesManager.isFavorite(id: item.id)
        }
    }

    private func matchesMediaFilter(_ item: MediaItem) -> Bool {
        switch mediaFilter {
        case .all: return true
        case .photos: return item.isImage
        case .videos: return item.isVideo
        case .audio: return item.isAudio
        #if !os(tvOS)
        case .documents: return item.isPDF
        #endif
        }
    }

    private func matchesWatchFilter(_ item: MediaItem) -> Bool {
        switch watchFilter {
        case .all: return true
        case .watched: return item.isVideo && playbackStore.isFinished(for: item)
        case .unwatched: return item.isVideo && !playbackStore.isFinished(for: item)
        }
    }

    func mediaSectionHeader(for count: Int) -> LocalizedStringResource {
        let baseHeader: LocalizedStringResource
        switch mediaFilter {
        case .all: baseHeader = .Strings.gallerySectionMediaCount(count)
        case .photos: baseHeader = .Strings.gallerySectionPhotosCount(count)
        case .videos: baseHeader = .Strings.gallerySectionVideosCount(count)
        case .audio: baseHeader = .Strings.gallerySectionAudioCount(count)
        #if !os(tvOS)
        case .documents: baseHeader = .Strings.gallerySectionDocumentsCount(count)
        #endif
        }

        var activeFilterLabels: [String] = []
        if favoriteFilter != .all {
            activeFilterLabels.append(String(localized: favoriteFilter.localizedTitle))
        }
        if watchFilter != .all {
            activeFilterLabels.append(String(localized: watchFilter.localizedTitle))
        }
        guard !activeFilterLabels.isEmpty else {
            return baseHeader
        }
        return .Strings.gallerySectionFilteredFormat(
            String(localized: baseHeader),
            activeFilterLabels.joined(separator: " • ")
        )
    }

    func sortItems(_ items: [MediaItem], by sortOption: SortOption) -> [MediaItem] {
        switch sortOption {
        case .nameAsc, .nameDesc:
            let order: ComparisonResult = sortOption == .nameAsc ? .orderedAscending : .orderedDescending
            return items.sorted { $0.name.localizedStandardCompare($1.name) == order }
        case .dateAsc, .dateDesc:
            let ascending = sortOption == .dateAsc
            return items.sorted {
                let lhsDate = $0.modifiedDate ?? .distantPast
                let rhsDate = $1.modifiedDate ?? .distantPast
                return ascending ? lhsDate < rhsDate : lhsDate > rhsDate
            }
        case .sizeAsc, .sizeDesc:
            let ascending = sortOption == .sizeAsc
            return items.sorted { ascending ? $0.size < $1.size : $0.size > $1.size }
        case .kindAsc, .kindDesc:
            return sortByKind(items, ascending: sortOption == .kindAsc)
        case .resolutionAsc, .resolutionDesc:
            return sortByNumericMetric(items, ascending: sortOption == .resolutionAsc) { Double($0.pixelResolution) }
        case .durationAsc, .durationDesc:
            return sortByNumericMetric(items, ascending: sortOption == .durationAsc) { $0.durationSeconds }
        }
    }

    private func sortByKind(_ items: [MediaItem], ascending: Bool) -> [MediaItem] {
        let tieOrder: ComparisonResult = ascending ? .orderedAscending : .orderedDescending
        return items.sorted { lhs, rhs in
            if lhs.kindRank != rhs.kindRank {
                return ascending ? lhs.kindRank < rhs.kindRank : lhs.kindRank > rhs.kindRank
            }
            return lhs.name.localizedStandardCompare(rhs.name) == tieOrder
        }
    }

    private func sortByNumericMetric(
        _ items: [MediaItem],
        ascending: Bool,
        metric: (MediaItem) -> Double
    ) -> [MediaItem] {
        items
            .map { (item: $0, value: metric($0)) }
            .sorted { lhs, rhs in
                if lhs.value <= 0 && rhs.value <= 0 {
                    return lhs.item.name.localizedStandardCompare(rhs.item.name) == .orderedAscending
                }
                if lhs.value <= 0 { return false }
                if rhs.value <= 0 { return true }
                if lhs.value != rhs.value {
                    return ascending ? lhs.value < rhs.value : lhs.value > rhs.value
                }
                return lhs.item.name.localizedStandardCompare(rhs.item.name) == .orderedAscending
            }
            .map(\.item)
    }

    // MARK: - Batch Selection Actions

    /// Toggles the selection status of a single media item, triggering light haptic feedback.
    func toggleSelection(for item: MediaItem) {
        if selectedItems.contains(item) {
            selectedItems.remove(item)
        } else {
            selectedItems.insert(item)
        }
        AppHapticFeedback.light()
    }

    /// Selects all visible media items if not already all selected; otherwise, clears the selection set.
    func toggleAllSelection(for pictures: [MediaItem]) {
        if selectedItems.count == pictures.count && !pictures.isEmpty {
            selectedItems.removeAll()
        } else {
            selectedItems = Set(pictures)
        }
        AppHapticFeedback.medium()
    }

    /// Toggles the favorite status across all selected items.
    func batchToggleFavorites() {
        let items = Array(selectedItems)
        guard !items.isEmpty else { return }
        let allAreFavs = items.allSatisfy { FavoritesManager.shared.isFavorite($0) }
        for item in items {
            if allAreFavs {
                if FavoritesManager.shared.isFavorite(item) {
                    FavoritesManager.shared.toggleFavorite(item)
                }
            } else {
                if !FavoritesManager.shared.isFavorite(item) {
                    FavoritesManager.shared.toggleFavorite(item)
                }
            }
        }
        AppHapticFeedback.medium()
    }

    /// Cancels any currently active batch save or batch share operation and resets progress flags.
    func cancelBatchTask() {
        batchTask?.cancel()
        batchTask = nil
        isBatchProcessing = false
        batchProgressMessage = nil
    }

    // MARK: - Batch Export to Photos

    /// Queues a confirmation dialog before downloading or saving items.
    func requestDownloadConfirmation(items: [MediaItem], kind: DownloadActionKind) {
        guard !items.isEmpty else { return }
        pendingDownloadConfirmation = PendingDownloadConfirmation(items: items, kind: kind)
    }

    /// Executes the currently pending download confirmation and clears it.
    func executePendingDownload() {
        guard let pending = pendingDownloadConfirmation else { return }
        pendingDownloadConfirmation = nil
        switch pending.kind {
        case .saveToPhotos:
            saveToPhotos(items: pending.items)
        case .downloadToFiles:
            downloadToFiles(items: pending.items)
        }
    }

    /// Exports selected media files to the user's Photos library concurrently using a bounded worker pool.
    func batchSaveToPhotos() {
        saveToPhotos(items: Array(selectedItems))
    }

    /// Exports the specified media items to the user's Photos library concurrently using a bounded worker pool.
    func saveToPhotos(items: [MediaItem]) {
        guard !items.isEmpty else { return }
        isBatchProcessing = true
        batchTask?.cancel()

        batchTask = Task { @MainActor in
            let outcome: (saved: Int, failed: Int)
            if items.count == 1, let item = items.first {
                let success = await saveSingleItemToPhotos(item)
                outcome = (success ? 1 : 0, success ? 0 : 1)
            } else {
                outcome = await saveMultipleItemsToPhotos(items)
            }

            guard !Task.isCancelled else {
                isBatchProcessing = false
                batchProgressMessage = nil
                return
            }

            isBatchProcessing = false
            batchProgressMessage = nil

            let toastMessage: String
            if outcome.failed > 0 && outcome.saved > 0 {
                toastMessage = String(localized: .Strings.gallerySavedToPhotosPartial(outcome.saved, items.count))
            } else if outcome.failed > 0 && outcome.saved == 0 {
                toastMessage = String(localized: .Strings.gallerySavedToPhotosFailed)
            } else {
                toastMessage = outcome.saved == 1
                    ? String(localized: .Strings.gallerySavedToPhotosSingle)
                    : String(localized: .Strings.gallerySavedToPhotosMultiple(outcome.saved))
            }

            withAnimation {
                isSelectionMode = false
                selectedItems.removeAll()
            }
            showToastMessage(toastMessage)
        }
    }

    private func saveSingleItemToPhotos(_ item: MediaItem) async -> Bool {
        batchProgressMessage = String(localized: .Strings.galleryDownloadStartingItem(item.name))
        let throttler = DownloadProgressThrottler()
        return await Self.saveSingleMediaItemToPhotos(item, manager: manager) { bytes, totalBytes in
            Task {
                guard await throttler.shouldReport(bytes: bytes, total: totalBytes) else { return }
                await MainActor.run {
                    guard let progress = Self.formatByteProgress(bytes: bytes, totalBytes: totalBytes) else { return }
                    self.batchProgressMessage = String(localized: .Strings.galleryDownloadProgressBytes(
                        progress.readStr,
                        progress.totalStr,
                        progress.percent
                    ))
                }
            }
        }
    }

    private func saveMultipleItemsToPhotos(_ items: [MediaItem]) async -> (saved: Int, failed: Int) {
        var completedCount = 0
        var savedCount = 0
        var failedCount = 0
        let total = items.count

        await withTaskGroup(of: Bool.self) { group in
            var iterator = items.makeIterator()
            let maxConcurrent = 3

            for _ in 0..<min(maxConcurrent, total) {
                if let nextItem = iterator.next() {
                    group.addTask { [manager = self.manager] in
                        await Self.saveSingleMediaItemToPhotos(nextItem, manager: manager)
                    }
                }
            }

            while let success = await group.next() {
                guard !Task.isCancelled else { break }
                completedCount += 1
                if success {
                    savedCount += 1
                } else {
                    failedCount += 1
                }
                batchProgressMessage = String(localized: .Strings.galleryBatchSavingToPhotos(completedCount, total))

                if let nextItem = iterator.next() {
                    group.addTask { [manager = self.manager] in
                        await Self.saveSingleMediaItemToPhotos(nextItem, manager: manager)
                    }
                }
            }
        }
        return (savedCount, failedCount)
    }

    private func downloadSingleItemToFile(_ item: MediaItem) async -> [URL] {
        batchProgressMessage = String(localized: .Strings.galleryDownloadStartingItem(item.name))
        let throttler = DownloadProgressThrottler()
        do {
            let url = try await manager.downloadItemToFile(for: item) { bytes, totalBytes in
                Task {
                    guard await throttler.shouldReport(bytes: bytes, total: totalBytes) else { return }
                    await MainActor.run {
                        guard let progress = Self.formatByteProgress(bytes: bytes, totalBytes: totalBytes) else { return }
                        self.batchProgressMessage = String(localized: .Strings.galleryDownloadProgressBytes(
                            progress.readStr,
                            progress.totalStr,
                            progress.percent
                        ))
                    }
                }
            }
            return [url]
        } catch {
            loge("Failed to download \(item.name) to file: \(error.localizedDescription)")
            return []
        }
    }

    private func downloadMultipleItemsToFiles(_ items: [MediaItem]) async -> [URL] {
        var downloadedURLs: [URL] = []
        let total = items.count

        for (index, item) in items.enumerated() {
            guard !Task.isCancelled else { break }
            batchProgressMessage = String(localized: .Strings.galleryDownloadBatchItemTitle(index + 1, total, item.name))
            let throttler = DownloadProgressThrottler()
            do {
                let url = try await manager.downloadItemToFile(for: item) { bytes, totalBytes in
                    Task {
                        guard await throttler.shouldReport(bytes: bytes, total: totalBytes) else { return }
                        await MainActor.run {
                            guard let progress = Self.formatByteProgress(bytes: bytes, totalBytes: totalBytes) else { return }
                            self.batchProgressMessage = String(localized: .Strings.galleryDownloadBatchItemDetail(
                                index + 1,
                                total,
                                item.name,
                                progress.readStr,
                                progress.totalStr,
                                progress.percent
                            ))
                        }
                    }
                }
                downloadedURLs.append(url)
            } catch {
                loge("Failed to download \(item.name) to file: \(error.localizedDescription)")
            }
        }
        return downloadedURLs
    }

    private static func formatByteProgress(
        bytes: Int64,
        totalBytes: Int64
    ) -> (readStr: String, totalStr: String, percent: String)? {
        guard totalBytes > 0 else { return nil }
        let readStr = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        let totalStr = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
        let percent = (Double(bytes) / Double(totalBytes)).formatted(.percent.precision(.fractionLength(0)))
        return (readStr, totalStr, percent)
    }

    /// Saves an individual media item (image or video) to the system Photos library.
    static func saveSingleMediaItemToPhotos(
        _ item: MediaItem,
        manager: StorageLocationManager,
        progress: (@Sendable (Int64, Int64) -> Void)? = nil
    ) async -> Bool {
        do {
            if item.isVideo {
                let localURL = try await manager.fetchVideoURL(for: item, progress: progress)
                #if !os(tvOS)
                try await PhotoLibrarySaver.saveVideoToPhotos(at: localURL)
                #endif
            } else {
                if let progress {
                    let localURL = try await manager.downloadItemToFile(for: item, progress: progress)
                    guard let image = UIImage(contentsOfFile: localURL.path) else {
                        return false
                    }
                    #if !os(tvOS)
                    try await PhotoLibrarySaver.saveImageToPhotos(image)
                    #endif
                } else {
                    guard let image = await manager.downloadImage(for: item) else {
                        return false
                    }
                    #if !os(tvOS)
                    try await PhotoLibrarySaver.saveImageToPhotos(image)
                    #endif
                }
            }
            return true
        } catch {
            loge("Failed to save \(item.name): \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Batch Download to Files

    /// Downloads selected media items directly to local files and prepares them for file export.
    func batchDownloadToFiles() {
        downloadToFiles(items: Array(selectedItems))
    }

    /// Downloads the specified media items directly to local files and prepares them for file export.
    func downloadToFiles(items: [MediaItem]) {
        guard !items.isEmpty else { return }
        isBatchProcessing = true
        batchTask?.cancel()

        batchTask = Task { @MainActor in
            let downloadedURLs: [URL]
            if items.count == 1, let item = items.first {
                downloadedURLs = await downloadSingleItemToFile(item)
            } else {
                downloadedURLs = await downloadMultipleItemsToFiles(items)
            }

            guard !Task.isCancelled else {
                isBatchProcessing = false
                batchProgressMessage = nil
                return
            }

            isBatchProcessing = false
            batchProgressMessage = nil

            if downloadedURLs.isEmpty {
                showToastMessage(String(localized: .Strings.galleryBatchDownloadFailed))
            } else {
                #if !os(tvOS)
                itemsPendingFileExport = downloadedURLs
                #else
                showToastMessage(String(localized: .Strings.galleryBatchDownloadedCount(downloadedURLs.count)))
                #endif
            }
        }
    }

    // MARK: - Batch Share Preparation

    /// Prepares selected media items for the system share sheet concurrently while strictly preserving selection order.
    func batchShare() {
        let items = Array(selectedItems)
        guard !items.isEmpty else { return }
        isBatchProcessing = true
        batchProgressMessage = String(localized: .Strings.galleryBatchPreparingShare)
        batchTask?.cancel()

        batchTask = Task { @MainActor in
            var shareables: [Any] = []
            let total = items.count
            var completedCount = 0

            await withTaskGroup(of: (Int, (any Sendable)?).self) { group in
                let itemQueue = Array(items.enumerated())
                var queueIndex = 0
                let maxConcurrent = 3

                for _ in 0..<min(maxConcurrent, total) where queueIndex < itemQueue.count {
                    let (idx, item) = itemQueue[queueIndex]
                    queueIndex += 1
                    group.addTask { [manager = self.manager] in
                        let result = await Self.prepareSingleItemForShare(item, manager: manager)
                        return (idx, result)
                    }
                }

                var indexedResults: [(Int, any Sendable)] = []
                while let (idx, result) = await group.next() {
                    guard !Task.isCancelled else { break }
                    completedCount += 1
                    batchProgressMessage = "\(String(localized: .Strings.galleryBatchPreparingShare)) (\(completedCount)/\(total))"

                    if let result {
                        indexedResults.append((idx, result))
                    }

                    if queueIndex < itemQueue.count {
                        let (nextIdx, nextItem) = itemQueue[queueIndex]
                        queueIndex += 1
                        group.addTask { [manager = self.manager] in
                            let nextResult = await Self.prepareSingleItemForShare(nextItem, manager: manager)
                            return (nextIdx, nextResult)
                        }
                    }
                }

                indexedResults.sort { $0.0 < $1.0 }
                shareables = indexedResults.map { $0.1 as Any }
            }

            guard !Task.isCancelled else {
                isBatchProcessing = false
                batchProgressMessage = nil
                return
            }

            isBatchProcessing = false
            batchProgressMessage = nil

            if !shareables.isEmpty {
                shareSheetItems = shareables
            }
        }
    }

    /// Prepares an individual media item for sharing by downloading its image or fetching its local video URL.
    static func prepareSingleItemForShare(_ item: MediaItem, manager: StorageLocationManager) async -> (any Sendable)? {
        if item.isVideo {
            do {
                return try await manager.fetchVideoURL(for: item)
            } catch {
                logw("Failed to fetch shareable video URL: \(error.localizedDescription)")
                return nil
            }
        } else {
            return await manager.downloadImage(for: item)
        }
    }
}
