//
//  PictureDetailViewModel.swift
//  fichier
//

import Foundation
import Observation
import UIKit
import SwiftUI
import FichierKit

/// ViewModel managing photo browsing, slideshow state, image/EXIF loading state,
/// and HUD controls for ``PictureDetailView``.
@Observable
@MainActor
final class PictureDetailViewModel {
    // MARK: - Dependencies

    let manager: StorageLocationManager
    let pictures: [MediaItem]
    let initialItem: MediaItem

    // MARK: - Presentation & Slideshow State

    var currentItem: MediaItem
    var isPlayingSlideshow: Bool
    var slideDirection: SlideDirection = .forward
    var showControls = true

    // MARK: - Media & Metadata State

    var currentImage: UIImage?
    var slideImageCache = SlideImageCache()
    var activeMetadata: PictureEXIFData?
    var showingInfoSheet = false
    var saveStatusMessage: String?
    var isSaving = false

    // MARK: - Auto-Hide Management

    private var autoHideTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?

    // MARK: - Derived State

    var currentIndex: Int {
        pictures.firstIndex(where: { $0.id == currentItem.id }) ?? 0
    }

    // MARK: - Initialization

    init(
        manager: StorageLocationManager,
        pictures: [MediaItem],
        initialItem: MediaItem,
        autoStartSlideshow: Bool = false
    ) {
        self.manager = manager
        let photos = pictures.filter(\.isImage)
        self.pictures = photos.isEmpty ? [initialItem] : photos
        self.initialItem = initialItem
        self.currentItem = initialItem
        self.isPlayingSlideshow = autoStartSlideshow
        if autoStartSlideshow {
            scheduleAutoHideControls()
        }
    }

    // MARK: - Auto-Hide Controls

    func cancelAutoHideTimer() {
        autoHideTask?.cancel()
        autoHideTask = nil
    }

    func scheduleAutoHideControls() {
        cancelAutoHideTimer()
        guard isPlayingSlideshow, showControls else { return }
        autoHideTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(3.5))
            } catch {
                return
            }
            guard !Task.isCancelled, self.isPlayingSlideshow else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                self.showControls = false
            }
        }
    }

    // MARK: - Actions

    func advanceToNext() {
        guard !pictures.isEmpty else { return }
        slideDirection = .forward
        let nextIndex = (currentIndex + 1) % pictures.count
        currentItem = pictures[nextIndex]
    }

    func goToPrevious() {
        guard !pictures.isEmpty else { return }
        slideDirection = .backward
        let prevIndex = (currentIndex - 1 + pictures.count) % pictures.count
        currentItem = pictures[prevIndex]
    }

    func toggleSlideshow() {
        if isPlayingSlideshow {
            stopSlideshow()
        } else {
            slideDirection = .forward
            isPlayingSlideshow = true
            if showControls {
                scheduleAutoHideControls()
            }
        }
    }

    /// Stops slideshow playback, cancels any pending control auto-hide timer, and restores HUD controls.
    func stopSlideshow() {
        guard isPlayingSlideshow else { return }
        isPlayingSlideshow = false
        cancelAutoHideTimer()
        showControls = true
    }

    func toggleControls() {
        showControls.toggle()
        if showControls && isPlayingSlideshow {
            scheduleAutoHideControls()
        } else {
            cancelAutoHideTimer()
        }
    }

    /// Purges cached adjacent slide images on system memory pressure, preserving the displayed photo.
    func handleMemoryWarning() {
        let currentID = currentItem.id
        let preserved = slideImageCache[currentID] ?? currentImage
        slideImageCache.removeAll()
        if let preserved {
            slideImageCache[currentID] = preserved
        }
    }

    // MARK: - Lookahead Prefetching

    /// Cancels any active prefetch task for upcoming photos.
    func cancelPrefetch() {
        prefetchTask?.cancel()
        prefetchTask = nil
    }

    /// Dispatches an asynchronous prefetch task for the next upcoming photo into memory/disk cache.
    func prefetchNext(after item: MediaItem) {
        cancelPrefetch()
        guard let idx = pictures.firstIndex(where: { $0.id == item.id }), pictures.count > 1 else { return }
        let nextIdx = (idx + 1) % pictures.count
        let nextItem = pictures[nextIdx]
        guard !nextItem.isVideo else { return }
        prefetchTask = Task { @MainActor in
            guard !Task.isCancelled else { return }
            if let img = await manager.downloadImage(for: nextItem) {
                guard !Task.isCancelled else { return }
                slideImageCache[nextItem.id] = img
            }
        }
    }
}
