//
//  AppNavigationCoordinator.swift
//  fichier
//
//  Created for Fichier Navigation.
//

import Foundation
import Observation
import SwiftUI
import FichierKit

/// Coordinates split-view column visibility, `NavigationStack` folder drill-down,
/// modal sheets, and full-screen media viewer presentations for the iOS app.
@Observable
@MainActor
public final class AppNavigationCoordinator {
    // MARK: - Stack & Split View State

    /// Path-based router driving the detail `NavigationStack`.
    public var router = NavigationRouter<AppNavigationDestination>()

    /// Root folder displayed at the base of the detail `NavigationStack`.
    public var rootFolder: MediaItem?

    /// Split view column visibility control (defaults to showing all columns on regular widths).
    public var columnVisibility: NavigationSplitViewVisibility = .all

    /// Preferred column when the split view is collapsed into a compact width.
    public var preferredCompactColumn: NavigationSplitViewColumn = .sidebar

    // MARK: - Modal & Viewer State

    /// Currently presented modal sheet, if any.
    public var activeSheet: AppNavigationSheet?

    /// Target photo presentation context containing the focused item and sibling gallery items.
    public var activePictureContext: MediaViewerContext?

    /// Target video presentation context containing the focused item and playlist items.
    public var activeVideoContext: MediaViewerContext?

    /// Preserved context for expanding `FloatingMiniPlayerView` back into `fullScreenCover`.
    public var activeMiniVideoContext: MediaViewerContext?

    /// Shared controller for the active full-screen or minimized video session.
    public var activeVideoController: VideoPlayerController?

    /// Current presentation mode of the active video player session.
    public var videoPresentationMode: VideoPresentationMode = .hidden

    /// Target audio presentation context containing the focused item and playlist tracks.
    public var activeAudioContext: MediaViewerContext?

    /// Preserved context for expanding `AudioFloatingMiniPlayerView` back into `fullScreenCover`.
    public var activeMiniAudioContext: MediaViewerContext?

    /// Shared controller for the active full-screen or minimized audio session.
    public var activeAudioController: AudioPlayerController?

    /// Current presentation mode of the active audio player session.
    public var audioPresentationMode: VideoPresentationMode = .hidden

    #if !os(tvOS)
    /// Target PDF presentation context containing the focused item and document items.
    public var activePDFContext: MediaViewerContext?
    #endif

    /// Signals `PictureDetailView` to start slideshow playback immediately on appearance.
    public var shouldAutoStartSlideshow = false

    // MARK: - Computed State

    /// The folder currently at the top of the detail navigation hierarchy.
    public var activeFolder: MediaItem? {
        router.currentDestination?.folderItem ?? rootFolder
    }

    /// `true` when the detail stack can pop back to a parent folder.
    public var canNavigateUp: Bool {
        router.canGoBack
    }

    // MARK: - Initialization

    /// Creates a new iOS navigation coordinator.
    public init() {}

    // MARK: - Folder Navigation

    /// Sets the root folder of the detail stack and clears any pushed subfolders.
    ///
    /// - Parameters:
    ///   - folder: Root folder or share to display at the base of the stack.
    ///   - showDetailOnCompact: Whether compact layouts should switch focus to the detail column.
    public func openRootFolder(_ folder: MediaItem, showDetailOnCompact: Bool = true) {
        rootFolder = folder
        router.popToRoot()
        if showDetailOnCompact {
            showDetailColumn()
        }
    }

    /// Pushes a subfolder onto the detail `NavigationStack`.
    ///
    /// If no root folder is currently set, promotes `folder` to the root folder instead.
    ///
    /// - Parameters:
    ///   - folder: Destination subfolder to push.
    ///   - showDetailOnCompact: Whether compact layouts should switch focus to the detail column.
    public func pushFolder(_ folder: MediaItem, showDetailOnCompact: Bool = true) {
        guard rootFolder != nil else {
            openRootFolder(folder, showDetailOnCompact: showDetailOnCompact)
            return
        }
        guard activeFolder?.id != folder.id else {
            if showDetailOnCompact {
                showDetailColumn()
            }
            return
        }
        router.push(.folder(folder))
        if showDetailOnCompact {
            showDetailColumn()
        }
    }

    /// Pops the topmost folder from the detail stack and returns the newly active folder.
    ///
    /// - Returns: The folder now at the top of the stack, or `nil` if no root is active.
    @discardableResult
    public func popFolder() -> MediaItem? {
        _ = router.pop()
        return activeFolder
    }

    /// Pops all pushed subfolders back to `rootFolder`.
    ///
    /// - Returns: The root folder, if one is active.
    @discardableResult
    public func popToRoot() -> MediaItem? {
        router.popToRoot()
        return rootFolder
    }

    /// Navigates directly to an ancestor folder by popping the `NavigationStack` to that level.
    ///
    /// - Parameter folder: Target folder selected from the path menu.
    public func navigateToFolderInStack(_ folder: MediaItem) {
        if let rootFolder, rootFolder.id == folder.id {
            router.popToRoot()
            return
        }

        if let targetIndex = router.path.lastIndex(where: {
            $0.folderItem.id == folder.id || $0.folderItem.path == folder.path
        }) {
            let nextIndex = router.path.index(after: targetIndex)
            if nextIndex < router.path.endIndex {
                router.path.removeSubrange(nextIndex..<router.path.endIndex)
            }
            return
        }

        openRootFolder(folder, showDetailOnCompact: false)
    }

    /// Returns the folder path ordered from `folder` up to the root folder (Finder title-menu order).
    ///
    /// Prefers the live `NavigationStack` entries (`rootFolder` + `router.path`) so menu items
    /// match pushed destinations by exact identity, falling back to `FolderNavigationCoordinator`.
    ///
    /// - Parameters:
    ///   - folder: Current folder being viewed.
    ///   - coordinator: Folder hierarchy coordinator used as fallback when stack history is unavailable.
    ///   - folderTree: Loaded sidebar tree nodes.
    /// - Returns: Ordered array starting with `folder` and ending with the root folder.
    public func finderPathItems(
        for folder: MediaItem,
        coordinator: FolderNavigationCoordinator,
        in folderTree: [MediaItem]
    ) -> [MediaItem] {
        if let rootFolder {
            let stackFolders = [rootFolder] + router.path.map(\.folderItem)
            if let currentIndex = stackFolders.lastIndex(where: { $0.id == folder.id }) {
                return Array(stackFolders[...currentIndex].reversed())
            }
        }
        return Array(buildAncestorChain(to: folder, coordinator: coordinator, in: folderTree).reversed())
    }

    /// Opens a folder selected from the sidebar, reconstructing its ancestor chain so
    /// `NavigationStack` back navigation traverses cleanly up to the drive/share root.
    ///
    /// - Parameters:
    ///   - folder: Selected folder in the sidebar tree.
    ///   - coordinator: Folder hierarchy coordinator used to resolve ancestor folders.
    ///   - folderTree: Loaded sidebar tree nodes.
    ///   - showDetailOnCompact: Whether compact layouts should switch focus to the detail column.
    public func openFolderFromSidebar(
        _ folder: MediaItem,
        coordinator: FolderNavigationCoordinator,
        in folderTree: [MediaItem],
        showDetailOnCompact: Bool = true
    ) {
        let chain = buildAncestorChain(to: folder, coordinator: coordinator, in: folderTree)
        guard let root = chain.first else {
            openRootFolder(folder, showDetailOnCompact: showDetailOnCompact)
            return
        }
        rootFolder = root
        let pushedDestinations = chain.dropFirst().map { AppNavigationDestination.folder($0) }
        router.replacePath(pushedDestinations)
        if showDetailOnCompact {
            showDetailColumn()
        }
    }

    /// Forces a compact `NavigationSplitView` to transition to the detail column.
    ///
    /// When the user returns to the sidebar via the system back button or swipe gesture,
    /// `preferredCompactColumn` can remain `.detail`. Toggling through `.sidebar` before
    /// setting `.detail` guarantees SwiftUI observes a state change and presents the detail view.
    public func showDetailColumn() {
        if preferredCompactColumn == .detail {
            preferredCompactColumn = .sidebar
            Task { @MainActor [weak self] in
                self?.preferredCompactColumn = .detail
            }
        } else {
            preferredCompactColumn = .detail
        }
    }

    /// Synchronizes the detail navigation stack when `StorageLocationManager.selectedFolder`
    /// changes outside direct stack interactions (such as initial location connection).
    ///
    /// - Parameters:
    ///   - selectedFolder: Newly active folder from storage state, or `nil` when cleared.
    ///   - coordinator: Folder hierarchy coordinator used to resolve ancestor folders.
    ///   - folderTree: Loaded sidebar tree nodes.
    public func syncSelectionFromStorage(
        _ selectedFolder: MediaItem?,
        coordinator: FolderNavigationCoordinator,
        in folderTree: [MediaItem]
    ) {
        guard let selectedFolder else {
            resetDetail()
            return
        }
        guard activeFolder?.id != selectedFolder.id else { return }
        openFolderFromSidebar(
            selectedFolder,
            coordinator: coordinator,
            in: folderTree,
            showDetailOnCompact: false
        )
    }

    /// Clears the detail root folder and navigation stack.
    public func resetDetail() {
        rootFolder = nil
        router.popToRoot()
    }

    // MARK: - Viewers & Sheets

    /// Presents the appropriate full-screen viewer for a selected media item.
    ///
    /// - Parameters:
    ///   - item: Focused media item.
    ///   - contextItems: Sibling items for swipe/playlist navigation.
    ///   - autoStartSlideshow: Whether image viewer should immediately start a slideshow.
    public func presentViewer(
        for item: MediaItem,
        contextItems: [MediaItem],
        autoStartSlideshow: Bool = false
    ) {
        let context = MediaViewerContext(item: item, contextItems: contextItems)
        #if !os(tvOS)
        if item.isPDF {
            activePDFContext = context
            return
        }
        #endif
        if item.isVideo {
            activeVideoContext = context
        } else if item.isAudio {
            activeAudioContext = context
        } else {
            activePictureContext = context
            shouldAutoStartSlideshow = autoStartSlideshow
        }
    }

    /// Presents or expands the video player for `item` while preserving an already-playing session if the same item is selected.
    public func presentVideo(
        manager: StorageLocationManager,
        item: MediaItem,
        contextItems: [MediaItem]
    ) {
        let videos = contextItems.filter { $0.isVideo }
        let resolvedVideos = videos.isEmpty ? [item] : videos
        let context = MediaViewerContext(item: item, contextItems: resolvedVideos)

        if let existing = activeVideoController, existing.currentItem.id == item.id {
            activeMiniVideoContext = context
            activeVideoContext = context
            videoPresentationMode = .fullScreen
            return
        }

        closeAudioPlayer(deactivateAudioSession: false)
        activeVideoController?.tearDownPlayer(deactivateAudioSession: false)
        activeVideoController = VideoPlayerController(
            manager: manager,
            videos: resolvedVideos,
            initialItem: item
        )
        activeMiniVideoContext = context
        activeVideoContext = context
        videoPresentationMode = .fullScreen
    }

    /// Minimizes the active full-screen video player into the floating mini player without stopping playback.
    public func minimizeVideoPlayer() {
        guard activeVideoController != nil else { return }
        if let activeVideoContext {
            activeMiniVideoContext = activeVideoContext
        }
        videoPresentationMode = .mini
        activeVideoContext = nil
    }

    /// Expands the floating mini player back into `fullScreenCover`.
    public func expandVideoPlayer() {
        guard let controller = activeVideoController else { return }
        let context = activeMiniVideoContext ?? MediaViewerContext(
            item: controller.currentItem,
            contextItems: controller.videos
        )
        activeMiniVideoContext = context
        videoPresentationMode = .fullScreen
        activeVideoContext = context
    }

    /// Stops playback, releases player resources, and hides the video player.
    public func closeVideoPlayer() {
        activeVideoController?.tearDownPlayer(deactivateAudioSession: true)
        activeVideoController = nil
        activeMiniVideoContext = nil
        activeVideoContext = nil
        videoPresentationMode = .hidden
    }

    /// Presents or expands the audio player for `item` while preserving an already-playing session if the same item is selected.
    public func presentAudio(
        manager: StorageLocationManager,
        item: MediaItem,
        contextItems: [MediaItem]
    ) {
        let tracks = contextItems.filter(\.isAudio)
        let resolvedTracks = tracks.isEmpty ? [item] : tracks
        let context = MediaViewerContext(item: item, contextItems: resolvedTracks)

        if let existing = activeAudioController, existing.currentItem.id == item.id {
            activeMiniAudioContext = context
            activeAudioContext = context
            audioPresentationMode = .fullScreen
            return
        }

        if activeVideoController != nil {
            activeVideoController?.tearDownPlayer(deactivateAudioSession: false)
            activeVideoController = nil
            activeMiniVideoContext = nil
            activeVideoContext = nil
            videoPresentationMode = .hidden
        }

        activeAudioController?.tearDownPlayer(deactivateAudioSession: false)
        activeAudioController = AudioPlayerController(
            manager: manager,
            tracks: resolvedTracks,
            initialItem: item,
            siblingItems: contextItems
        )
        activeMiniAudioContext = context
        activeAudioContext = context
        audioPresentationMode = .fullScreen
    }

    /// Minimizes the active full-screen audio player into the floating mini player without stopping playback.
    public func minimizeAudioPlayer() {
        guard activeAudioController != nil else { return }
        if let activeAudioContext {
            activeMiniAudioContext = activeAudioContext
        }
        audioPresentationMode = .mini
        activeAudioContext = nil
    }

    /// Expands the floating mini audio player back into `fullScreenCover`.
    public func expandAudioPlayer() {
        guard let controller = activeAudioController else { return }
        let context = activeMiniAudioContext ?? MediaViewerContext(
            item: controller.currentItem,
            contextItems: controller.tracks
        )
        activeMiniAudioContext = context
        audioPresentationMode = .fullScreen
        activeAudioContext = context
    }

    /// Stops audio playback, releases player resources, and hides the audio player.
    public func closeAudioPlayer(deactivateAudioSession: Bool = true) {
        activeAudioController?.tearDownPlayer(deactivateAudioSession: deactivateAudioSession)
        activeAudioController = nil
        activeMiniAudioContext = nil
        activeAudioContext = nil
        audioPresentationMode = .hidden
    }

    /// Starts an automatic slideshow from the first image in `items`.
    ///
    /// - Parameter items: Currently displayed media items.
    public func presentSlideshow(from items: [MediaItem]) {
        guard let firstImage = items.first(where: \.isImage) else { return }
        presentViewer(for: firstImage, contextItems: items, autoStartSlideshow: true)
    }

    // MARK: - Private Helpers

    private func buildAncestorChain(
        to target: MediaItem,
        coordinator: FolderNavigationCoordinator,
        in folderTree: [MediaItem]
    ) -> [MediaItem] {
        var chain: [MediaItem] = [target]
        var visitedIDs: Set<String> = [target.id]
        var current = target
        let maxDepth = 64

        while chain.count < maxDepth,
              !coordinator.isRootFolder(current),
              let parent = coordinator.resolveParentFolder(for: current, in: folderTree),
              !visitedIDs.contains(parent.id) {
            chain.append(parent)
            visitedIDs.insert(parent.id)
            current = parent
        }

        return chain.reversed()
    }
}
