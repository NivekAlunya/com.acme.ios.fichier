//
//  MediaGridViewModel+BatchActions.swift
//  fichier
//

import Foundation
import Wappn

extension MediaGridViewModel {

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
