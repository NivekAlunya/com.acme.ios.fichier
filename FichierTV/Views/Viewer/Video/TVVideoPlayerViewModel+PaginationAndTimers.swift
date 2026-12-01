//
//  TVVideoPlayerViewModel+PaginationAndTimers.swift
//  FichierTV
//

import SwiftUI
import os
import FichierKit

@MainActor
extension TVVideoPlayerViewModel {
    // MARK: - Inactivity Timer & Resume Playback

    public func resetInactivityTimer() {
        autoHideTask?.cancel()
        guard isPlaying, !isScrubbing, !isShowingTracksSheet, !isShowingChaptersSheet, !isShowingSpeedSheet, !isRemoteSeekHolding else { return }

        autoHideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            if self.isPlaying && !self.isScrubbing && !self.isShowingTracksSheet && !self.isShowingChaptersSheet && !self.isShowingSpeedSheet && !self.isRemoteSeekHolding {
                withAnimation(.snappy) {
                    self.showOverlay = false
                }
            }
        }
    }

    func restorePlaybackPosition(for itemID: String, on engine: any PlayerEngine) {
        playbackPositionRestoreTask?.cancel()
        playbackPositionRestoreTask = Task { [weak self] in
            guard let self else { return }
            if let savedTime = await self.playbackStore.playbackPosition(for: itemID),
               !Task.isCancelled,
               self.currentItem.id == itemID {
                engine.seek(to: savedTime)
                self.currentTime = engine.currentTime
            }
        }
    }

    func startProgressPersistenceLoop() {
        progressPersistenceTask?.cancel()
        progressPersistenceTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self else { return }
                if self.isPlaying {
                    let itemID = self.currentItem.id
                    let time = self.currentTime
                    let dur = self.duration
                    await self.playbackStore.savePlaybackPosition(itemID: itemID, time: time, duration: dur)
                }
            }
        }
    }

    func saveCurrentProgressSnapshot() {
        let itemID = currentItem.id
        let time = currentTime
        let dur = duration
        Task { [playbackStore] in
            await playbackStore.savePlaybackPosition(itemID: itemID, time: time, duration: dur)
        }
    }

    // MARK: - Multi-Page Source Lookahead & Video Pagination

    func scheduleLookaheadIfNeeded() {
        let bufferedAhead = (videos.count - 1) - currentIndex
        guard hasMoreSourcePages, bufferedAhead <= 5, paginationTask == nil else { return }
        paginationTask = Task { [weak self] in
            guard let self else { return }
            await self.performFetchLookaheadVideos(targetBufferCount: 6)
        }
    }

    func loadMoreAndAdvance() {
        guard paginationTask == nil else { return }
        paginationTask = Task { [weak self] in
            guard let self else { return }
            await self.performFetchLookaheadVideos(targetBufferCount: 1, advanceWhenReady: true)
        }
    }

    private func performFetchLookaheadVideos(targetBufferCount: Int, advanceWhenReady: Bool = false) async {
        defer { paginationTask = nil }
        guard hasMoreSourcePages, let context = paginationContext else { return }

        if paginationSource == nil {
            paginationSource = await resolver.resolve(sourceID: context.sourceID)
        }
        guard !Task.isCancelled, let source = paginationSource else {
            hasMoreSourcePages = false
            return
        }

        while !Task.isCancelled && hasMoreSourcePages {
            let bufferedAhead = (videos.count - 1) - currentIndex
            if !advanceWhenReady && bufferedAhead >= targetBufferCount {
                break
            }

            let page = nextPageToFetch
            do {
                let fetched = try await source.fetchItems(
                    in: context.folder,
                    sortBy: context.sortKey,
                    order: context.sortOrder,
                    page: page,
                    pageSize: context.pageSize
                )
                guard !Task.isCancelled else { break }

                nextPageToFetch = page + 1
                if fetched.count < context.pageSize {
                    hasMoreSourcePages = false
                }

                let newVideos = fetched.filter { $0.type == .video && seenItemIDs.insert($0.id).inserted }

                if !newVideos.isEmpty {
                    videos.append(contentsOf: newVideos)
                    if advanceWhenReady && currentIndex < videos.count - 1 {
                        saveCurrentProgressSnapshot()
                        currentIndex += 1
                        loadCurrentVideo()
                        break
                    }
                }
            } catch {
                Self.logger.error("Failed to paginate video source: \(error.localizedDescription)")
                hasMoreSourcePages = false
                break
            }
        }
    }

    // MARK: - Folder Icon & Engine Helpers

    func linkFolderThumbnail(for playedItem: MediaSourceItem) {
        Task(priority: .utility) {
            let targetSize = CGSize(width: 440, height: 260)
            let thumb: UIImage?
            if let phID = playedItem.phAssetIdentifier {
                thumb = await PhotoThumbnailLoader.shared.loadThumbnail(for: phID, targetSize: targetSize)
            } else if let localURL = playedItem.localURL, localURL.isFileURL {
                thumb = await SMBVideoThumbnailLoader.shared.loadThumbnail(
                    from: localURL,
                    fileName: playedItem.name,
                    targetSize: targetSize
                )
            } else if let sourceID = playedItem.sourceID,
                      let share = playedItem.smbShare,
                      let path = playedItem.smbPath {
                thumb = await SMBVideoThumbnailLoader.shared.loadThumbnail(
                    sourceID: sourceID,
                    share: share,
                    path: path,
                    fileName: playedItem.name,
                    fileSize: playedItem.size,
                    targetSize: targetSize
                )
            } else {
                thumb = nil
            }
            if let thumb {
                playedItem.linkThumbnailAsFolderIcon(thumb)
            }
        }
    }

    /// Switches between native AVPlayer and extended VLC playback engines, starting from the beginning
    /// of the video and clearing saved resume progress.
    public func switchEngine() {
        let nextKind: PlayerEngineKind = (activeEngineKind == .native) ? .extended : .native
        let itemID = currentItem.id
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.playbackStore.clearPlaybackPosition(for: itemID)
            guard !Task.isCancelled, self.currentItem.id == itemID else { return }
            self.loadCurrentVideo(preferredEngine: nextKind)
        }
    }

    /// Determines preferred engine before attempting playback.
    public func preferredEngineKind(for item: MediaSourceItem) -> PlayerEngineKind {
        if item.phAssetIdentifier != nil {
            return .native
        }
        let ext = (item.name as NSString).pathExtension.lowercased()
        return SupportedMediaTypes.isExtendedVideo(extension: ext) ? .extended : .native
    }
}
