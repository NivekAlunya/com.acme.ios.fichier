//
//  MediaBrowserSplitView.swift
//  fichier
//
//

import SwiftUI
import FichierKit

/// Root visual container for the application, organizing navigation into a two-column `NavigationSplitView`
/// paired with a `NavigationStack` in the detail column.
///
/// ### Architecture & Navigation Hierarchy
/// - **Column 1 (Sidebar)**: `LocationsSidebarView` displays available storage roots (Photos, Local, iCloud, SMB)
///   alongside the hierarchical folder tree (`SidebarFolderTreeView`) for the active drive or share.
/// - **Column 2 (Detail)**: `NavigationStack` driven by `AppNavigationCoordinator` pushes `MediaGridView`
///   instances for hierarchical folder drill-down with native back navigation and swipe gestures.
///
/// Also coordinates full-screen viewers:
/// - `PictureDetailView` for full-resolution photo inspection and automated slideshows.
/// - `VideoDetailView` for custom AVPlayer video playback and audio/subtitle track selection.
/// - `PDFDetailView` for document rendering via PDFKit.
public struct MediaBrowserSplitView: View {
    /// Centralized storage location manager driving application state.
    @State private var storageManager = StorageLocationManager()

    /// Coordinator managing `NavigationStack` path, sheets, and media viewers.
    @State private var navigation = AppNavigationCoordinator()

    /// Selected sidebar item driving native `NavigationSplitView` compact push and regular highlight.
    @State private var selectedSidebarItem: SidebarItem?

    /// Tracks which location ID is currently in the process of connecting to show spinners.
    @State private var connectingLocationID: String?

    /// Cancellable background task handling asynchronous location selection.
    @State private var connectionTask: Task<Void, Never>?

    /// Shared namespace coordinating zoom-from-thumbnail full-screen viewer transitions.
    @Namespace private var viewerTransitionNamespace

    @State private var miniPlayerCorner: MiniPlayerCorner = .bottomTrailing
    @State private var splitViewSize: CGSize = .zero

    /// Default public initializer.
    public init() {}

    public var body: some View {
        NavigationSplitView(
            columnVisibility: $navigation.columnVisibility,
            preferredCompactColumn: $navigation.preferredCompactColumn
        ) {
            LocationsSidebarView(
                manager: storageManager,
                selection: $selectedSidebarItem,
                showingAddRemote: sheetBinding(for: .addRemote),
                showingSettings: sheetBinding(for: .settings),
                connectingLocationID: connectingLocationID,
                onSelectLocation: { location in
                    selectLocation(location)
                },
                onSelectShare: { share in
                    selectShare(share)
                },
                onSelectFolder: { folder in
                    navigation.openFolderFromSidebar(
                        folder,
                        coordinator: storageManager.navigationCoordinator,
                        in: storageManager.folderTree
                    )
                    Task {
                        await storageManager.selectAndLoadFolder(folder)
                    }
                }
            )
            .onChange(of: selectedSidebarItem) { _, newSelection in
                guard let newSelection else { return }
                switch newSelection {
                case .location(let location):
                    selectLocation(location)
                case .share(let share):
                    selectShare(share)
                }
            }
        } detail: {
            NavigationStack(path: $navigation.router.path) {
                Group {
                    if let rootFolder = navigation.rootFolder ?? storageManager.selectedFolder {
                        makeGridView(for: rootFolder)
                            .id(rootFolder.id)
                    } else {
                        emptyFolderSelectionView
                            .navigationTitle(
                                storageManager.selectedFolder?.name
                                    ?? String(localized: .Strings.connectionTitleFiles)
                            )
                    }
                }
                .fichierAtmosphericBackground()
                .navigationDestination(for: AppNavigationDestination.self) { destination in
                    switch destination {
                    case .folder(let folder):
                        makeGridView(for: folder)
                            .fichierAtmosphericBackground()
                    }
                }
            }
        }
        .onChange(of: navigation.router.path) { oldPath, newPath in
            guard let targetFolder = navigation.activeFolder,
                  storageManager.selectedFolder?.id != targetFolder.id else {
                return
            }
            if newPath.count < oldPath.count {
                storageManager.activateFolderWithoutReload(targetFolder)
                return
            }
            Task {
                await storageManager.selectAndLoadFolder(targetFolder)
            }
        }
        .onChange(of: storageManager.selectedFolder) { _, newFolder in
            navigation.syncSelectionFromStorage(
                newFolder,
                coordinator: storageManager.navigationCoordinator,
                in: storageManager.folderTree
            )
        }
        .fullScreenCover(item: $navigation.activePictureContext) { context in
            PictureDetailView(
                manager: storageManager,
                pictures: context.resolvedItems(matching: \.isImage),
                initialItem: context.item,
                autoStartSlideshow: navigation.shouldAutoStartSlideshow
            )
            .navigationTransition(.zoom(sourceID: context.item.id, in: viewerTransitionNamespace))
        }
        .fullScreenCover(item: $navigation.activeVideoContext) { context in
            if let controller = navigation.activeVideoController {
                VideoDetailView(
                    controller: controller,
                    onMinimize: {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                            navigation.minimizeVideoPlayer()
                        }
                    },
                    onClose: {
                        navigation.closeVideoPlayer()
                    }
                )
                .navigationTransition(.zoom(sourceID: context.item.id, in: viewerTransitionNamespace))
            }
        }
        .onChange(of: navigation.activeVideoContext?.id) { oldID, newID in
            guard oldID != nil, newID == nil,
                  navigation.videoPresentationMode == .fullScreen,
                  let controller = navigation.activeVideoController else {
                return
            }
            let isPlaying = controller.playbackState.isPlaying
                || (controller.engine?.isPlaying == true)
            if isPlaying {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                    navigation.videoPresentationMode = .mini
                }
            } else {
                navigation.closeVideoPlayer()
            }
        }
        .fullScreenCover(item: $navigation.activeAudioContext) { context in
            if let controller = navigation.activeAudioController {
                AudioDetailView(
                    controller: controller,
                    onMinimize: {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                            navigation.minimizeAudioPlayer()
                        }
                    },
                    onClose: {
                        navigation.closeAudioPlayer()
                    }
                )
                .navigationTransition(.zoom(sourceID: context.item.id, in: viewerTransitionNamespace))
            }
        }
        .onChange(of: navigation.activeAudioContext?.id) { oldID, newID in
            guard oldID != nil, newID == nil,
                  navigation.audioPresentationMode == .fullScreen,
                  let controller = navigation.activeAudioController else {
                return
            }
            let isPlaying = controller.playbackState.isPlaying
                || (controller.engine?.isPlaying == true)
            if isPlaying {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                    navigation.audioPresentationMode = .mini
                }
            } else {
                navigation.closeAudioPlayer()
            }
        }
        #if !os(tvOS)
        .fullScreenCover(item: $navigation.activePDFContext) { context in
            PDFDetailView(
                manager: storageManager,
                documents: context.resolvedItems(matching: \.isPDF),
                initialItem: context.item
            )
            .navigationTransition(.zoom(sourceID: context.item.id, in: viewerTransitionNamespace))
        }
        #endif
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            splitViewSize = newSize
        }
        .overlay(alignment: .topLeading) {
            if navigation.videoPresentationMode == .mini,
               navigation.activeVideoContext == nil,
               let controller = navigation.activeVideoController {
                FloatingMiniPlayerView(
                    controller: controller,
                    containerSize: splitViewSize,
                    corner: $miniPlayerCorner,
                    onExpand: {
                        navigation.expandVideoPlayer()
                    },
                    onClose: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            navigation.closeVideoPlayer()
                        }
                    }
                )
                .transition(.scale(scale: 0.85).combined(with: .opacity))
                .zIndex(90)
            }
        }
        .overlay(alignment: .topLeading) {
            if navigation.audioPresentationMode == .mini,
               navigation.activeAudioContext == nil,
               let controller = navigation.activeAudioController {
                AudioFloatingMiniPlayerView(
                    controller: controller,
                    containerSize: splitViewSize,
                    corner: $miniPlayerCorner,
                    onExpand: {
                        navigation.expandAudioPlayer()
                    },
                    onClose: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            navigation.closeAudioPlayer()
                        }
                    }
                )
                .transition(.scale(scale: 0.85).combined(with: .opacity))
                .zIndex(89)
            }
        }
        .sheet(item: $navigation.activeSheet) { sheet in
            switch sheet {
            case .settings:
                AppSettingsView(manager: storageManager)
            case .addRemote:
                SMBConnectWithDiscoveryView(smbManager: storageManager)
            }
        }
        .onDisappear {
            connectionTask?.cancel()
            connectionTask = nil
            connectingLocationID = nil
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private func makeGridView(for folder: MediaItem) -> some View {
        MediaGridView(
            manager: storageManager,
            folder: folder,
            viewerTransitionNamespace: viewerTransitionNamespace,
            onSelectFolder: { subfolder in
                navigation.pushFolder(subfolder)
                Task {
                    await storageManager.selectAndLoadFolder(subfolder)
                }
            },
            onStartSlideshow: { currentDisplayPictures in
                AppKeyboardDismissal.dismiss()
                navigation.presentSlideshow(from: currentDisplayPictures)
            },
            onSelectPicture: { item, currentDisplayPictures in
                AppKeyboardDismissal.dismiss()
                if item.isVideo {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                        navigation.presentVideo(
                            manager: storageManager,
                            item: item,
                            contextItems: currentDisplayPictures
                        )
                    }
                } else if item.isAudio {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
                        navigation.presentAudio(
                            manager: storageManager,
                            item: item,
                            contextItems: currentDisplayPictures
                        )
                    }
                } else {
                    navigation.presentViewer(for: item, contextItems: currentDisplayPictures)
                }
            }
        )
        .navigationTitle(folder.name)
        #if !os(tvOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarRole(.editor)
        #endif
        .toolbarTitleMenu {
            let pathItems = navigation.finderPathItems(
                for: folder,
                coordinator: storageManager.navigationCoordinator,
                in: storageManager.folderTree
            )
            Section {
                ForEach(pathItems) { pathFolder in
                    Button {
                        guard pathFolder.id != folder.id else { return }
                        navigation.navigateToFolderInStack(pathFolder)
                        Task {
                            await storageManager.selectAndLoadFolder(pathFolder)
                        }
                    } label: {
                        Label(
                            pathFolder.name,
                            systemImage: pathFolder.id == folder.id
                                ? "checkmark.circle.fill"
                                : (storageManager.navigationCoordinator.isRootFolder(pathFolder) ? "externaldrive" : "folder")
                        )
                    }
                    .disabled(pathFolder.id == folder.id)
                }
            }

            let subfolders = storageManager.selectedFolder?.id == folder.id
                ? storageManager.currentFolders.sorted {
                    $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                : []
            if !subfolders.isEmpty {
                Section(.Strings.folders) {
                    ForEach(subfolders) { subfolder in
                        Button {
                            navigation.pushFolder(subfolder)
                            Task {
                                await storageManager.selectAndLoadFolder(subfolder)
                            }
                        } label: {
                            Label(subfolder.name, systemImage: "folder")
                        }
                    }
                }
            }
        }
    }

    private var emptyFolderSelectionView: some View {
        ContentUnavailableView {
            Label(
                String(localized: .Strings.galleryNoFolderSelectedTitle),
                systemImage: "photo.on.rectangle.angled"
            )
        } description: {
            VStack(spacing: 8) {
                Text(.Strings.galleryNoFolderSelectedDescription)
                HStack(spacing: 5) {
                    Image(systemName: "sidebar.leading")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                    Text(.Strings.selectStorageSidebarInstruction)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Helpers

    private func sheetBinding(for sheet: AppNavigationSheet) -> Binding<Bool> {
        Binding(
            get: { navigation.activeSheet == sheet },
            set: { isPresented in
                if isPresented {
                    navigation.activeSheet = sheet
                } else if navigation.activeSheet == sheet {
                    navigation.activeSheet = nil
                }
            }
        )
    }

    /// Asynchronously activates a storage location with haptic feedback and cooperative task cancellation.
    ///
    /// - Parameter location: The target location selected by the user.
    private func selectLocation(_ location: StorageLocation) {
        if storageManager.isConnected && storageManager.currentLocation?.id == location.id {
            if location.kind == .smb {
                if let share = storageManager.selectedShare {
                    navigation.openRootFolder(share)
                    Task {
                        if storageManager.loadedFolderID != share.id {
                            await storageManager.selectShare(share)
                        }
                    }
                } else {
                    navigation.preferredCompactColumn = .sidebar
                }
            } else if let root = storageManager.folderTree.first ?? navigation.rootFolder ?? storageManager.selectedFolder {
                navigation.openRootFolder(root)
                Task {
                    if storageManager.loadedFolderID != root.id {
                        await storageManager.selectAndLoadFolder(root)
                    }
                }
            } else {
                navigation.preferredCompactColumn = .sidebar
            }
            return
        }

        connectionTask?.cancel()
        connectingLocationID = location.id
        AppHapticFeedback.light()

        connectionTask = Task {
            await storageManager.selectLocation(location)
            guard !Task.isCancelled else { return }
            connectingLocationID = nil
            if storageManager.isConnected {
                if location.kind == .smb {
                    // Keep sidebar focused so the expanded shares list is immediately visible
                    navigation.preferredCompactColumn = .sidebar
                } else if let target = storageManager.selectedFolder ?? storageManager.folderTree.first {
                    navigation.openFolderFromSidebar(
                        target,
                        coordinator: storageManager.navigationCoordinator,
                        in: storageManager.folderTree
                    )
                } else {
                    navigation.preferredCompactColumn = .sidebar
                }
            }
        }
    }

    /// Selects an SMB share as the active browsing source with haptic feedback.
    ///
    /// - Parameter share: The target SMB share selected from the sidebar.
    private func selectShare(_ share: MediaItem) {
        AppHapticFeedback.light()
        navigation.openRootFolder(share)
        Task {
            await storageManager.selectShare(share)
        }
    }
}
