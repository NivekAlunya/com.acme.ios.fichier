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

    /// Split view column visibility control (defaults to showing all columns on regular widths).
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    /// Column focus preference for compact iPhone size classes.
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .sidebar

    /// Tracks which location ID is currently in the process of connecting to show spinners.
    @State private var connectingLocationID: String?

    /// Cancellable background task handling asynchronous location selection.
    @State private var connectionTask: Task<Void, Never>?

    /// Shared namespace coordinating zoom-from-thumbnail full-screen viewer transitions.
    @Namespace private var viewerTransitionNamespace

    /// Default public initializer.
    public init() {}

    public var body: some View {
        NavigationSplitView(
            columnVisibility: $columnVisibility,
            preferredCompactColumn: $preferredCompactColumn
        ) {
            LocationsSidebarView(
                manager: storageManager,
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
                        preferredCompactColumn = .detail
                    }
                }
            )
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
            VideoDetailView(
                manager: storageManager,
                videos: context.resolvedItems(matching: \.isVideo),
                initialItem: context.item
            )
            .navigationTransition(.zoom(sourceID: context.item.id, in: viewerTransitionNamespace))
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
                navigation.presentViewer(for: item, contextItems: currentDisplayPictures)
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
                        if storageManager.selectedFolder?.id != share.id {
                            await storageManager.selectShare(share)
                        }
                        preferredCompactColumn = .detail
                    }
                } else {
                    preferredCompactColumn = .sidebar
                }
            } else if let root = navigation.rootFolder ?? storageManager.folderTree.first ?? storageManager.selectedFolder {
                navigation.openRootFolder(root)
                Task {
                    if storageManager.selectedFolder?.id != root.id {
                        await storageManager.selectAndLoadFolder(root)
                    }
                    preferredCompactColumn = .detail
                }
            } else {
                preferredCompactColumn = .sidebar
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
                    preferredCompactColumn = .sidebar
                } else if let root = storageManager.selectedFolder ?? storageManager.folderTree.first {
                    navigation.openRootFolder(root)
                    preferredCompactColumn = .detail
                } else {
                    preferredCompactColumn = .sidebar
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
            preferredCompactColumn = .detail
        }
    }
}
