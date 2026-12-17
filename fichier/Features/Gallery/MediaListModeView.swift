//
//  MediaListModeView.swift
//  fichier
//

import SwiftUI
import FichierKit

/// Vertical list mode presentation rendering subfolders and detailed media metadata rows.
@MainActor
struct MediaListModeView: View {
    @Environment(\.fichierTheme) private var theme
    let manager: StorageLocationManager
    let folders: [MediaItem]
    let pictures: [MediaItem]
    let isSelectionMode: Bool
    let mediaSectionHeader: LocalizedStringResource
    let selectedItems: Set<MediaItem>
    let currentDirectoryID: String
    var viewerTransitionNamespace: Namespace.ID?
    let onNavigateToFolder: (MediaItem) -> Void
    let onSelectPicture: (MediaItem, [MediaItem]) -> Void
    let onToggleSelection: (MediaItem) -> Void
    let onEnterSelectionMode: (MediaItem) -> Void
    let onRefresh: () async -> Void
    var onRequestRename: ((MediaItem) -> Void)?
    var onRequestMove: ((MediaItem) -> Void)?
    var onRequestDelete: ((MediaItem) -> Void)?
    var onRequestSaveToPhotos: ((MediaItem) -> Void)?
    var onRequestDownloadToFiles: ((MediaItem) -> Void)?
    
    init(
        manager: StorageLocationManager,
        folders: [MediaItem],
        pictures: [MediaItem],
        mediaSectionHeader: LocalizedStringResource = .Strings.gallerySectionMediaCount(0),
        isSelectionMode: Bool,
        selectedItems: Set<MediaItem>,
        currentDirectoryID: String,
        viewerTransitionNamespace: Namespace.ID? = nil,
        onNavigateToFolder: @escaping (MediaItem) -> Void,
        onSelectPicture: @escaping (MediaItem, [MediaItem]) -> Void,
        onToggleSelection: @escaping (MediaItem) -> Void,
        onEnterSelectionMode: @escaping (MediaItem) -> Void,
        onRefresh: @escaping () async -> Void,
        onRequestRename: ((MediaItem) -> Void)? = nil,
        onRequestMove: ((MediaItem) -> Void)? = nil,
        onRequestDelete: ((MediaItem) -> Void)? = nil,
        onRequestSaveToPhotos: ((MediaItem) -> Void)? = nil,
        onRequestDownloadToFiles: ((MediaItem) -> Void)? = nil
    ) {
        self.manager = manager
        self.folders = folders
        self.pictures = pictures
        self.mediaSectionHeader = mediaSectionHeader
        self.isSelectionMode = isSelectionMode
        self.selectedItems = selectedItems
        self.currentDirectoryID = currentDirectoryID
        self.viewerTransitionNamespace = viewerTransitionNamespace
        self.onNavigateToFolder = onNavigateToFolder
        self.onSelectPicture = onSelectPicture
        self.onToggleSelection = onToggleSelection
        self.onEnterSelectionMode = onEnterSelectionMode
        self.onRefresh = onRefresh
        self.onRequestRename = onRequestRename
        self.onRequestMove = onRequestMove
        self.onRequestDelete = onRequestDelete
        self.onRequestSaveToPhotos = onRequestSaveToPhotos
        self.onRequestDownloadToFiles = onRequestDownloadToFiles
    }
    
    var body: some View {
        ScrollViewReader { proxy in
            List {
                if !folders.isEmpty {
                    Section(String(localized: .Strings.gallerySectionSubfoldersCount(folders.count))) {
                        ForEach(folders) { subfolder in
                            Button {
                                onNavigateToFolder(subfolder)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "folder.fill")
                                        .font(.title3)
                                        .foregroundColor(theme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(subfolder.name)
                                            .foregroundColor(.primary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .id(subfolder.id)
                            .contextMenu(isSelectionMode ? nil : ContextMenu {
                                MediaFolderContextMenu(
                                    folder: subfolder,
                                    canManage: manager.canManageItem(subfolder),
                                    onRequestRename: onRequestRename,
                                    onRequestMove: onRequestMove,
                                    onRequestDelete: onRequestDelete
                                )
                            })
                        }
                    }
                    .id("topOfList")
                }
                
                if !pictures.isEmpty {
                    Section(String(localized: mediaSectionHeader)) {
                        ForEach(pictures) { pic in
                            Button {
                                if isSelectionMode {
                                    onToggleSelection(pic)
                                } else {
                                    onSelectPicture(pic, pictures)
                                }
                            } label: {
                                MediaListRowCell(
                                    manager: manager,
                                    item: pic,
                                    isSelected: selectedItems.contains(pic),
                                    isSelectionMode: isSelectionMode
                                )
                                .optionalMatchedTransitionSource(id: pic.id, in: viewerTransitionNamespace)
                            }
                            .buttonStyle(.plain)
                            .simultaneousGesture(
                                LongPressGesture().onEnded { _ in
                                    if !isSelectionMode {
                                        onEnterSelectionMode(pic)
                                    }
                                }
                            )
                            .contextMenu(isSelectionMode ? nil : ContextMenu {
                                MediaItemContextMenu(
                                    item: pic,
                                    canManage: manager.canManageItem(pic),
                                    onEnterSelectionMode: onEnterSelectionMode,
                                    onRequestRename: onRequestRename,
                                    onRequestMove: onRequestMove,
                                    onRequestDelete: onRequestDelete,
                                    onRequestSaveToPhotos: onRequestSaveToPhotos,
                                    onRequestDownloadToFiles: onRequestDownloadToFiles,
                                    onInvalidateThumbnail: { item in
                                        await manager.invalidateThumbnail(for: item)
                                    }
                                )
                            })
                        }
                    }
                    .id(folders.isEmpty ? "topOfList" : "picturesSection")
                }
            }
            #if !os(tvOS)
            .scrollDismissesKeyboard(.immediately)
            .scrollContentBackground(.hidden)
            #endif
            .onChange(of: currentDirectoryID) { _, newDirectoryID in
                if manager.lastOpenedSubfolderIDByParentID[newDirectoryID] == nil {
                    proxy.scrollTo("topOfList", anchor: .top)
                }
            }
            .onChange(of: folders) { _, _ in
                restoreScrollToOpenedSubfolderIfNeeded(proxy: proxy)
            }
            .onAppear {
                restoreScrollToOpenedSubfolderIfNeeded(proxy: proxy)
            }
            .refreshable {
                await onRefresh()
            }
        }
    }

    private func restoreScrollToOpenedSubfolderIfNeeded(proxy: ScrollViewProxy) {
        guard let targetID = manager.lastOpenedSubfolderIDByParentID[currentDirectoryID],
              folders.contains(where: { $0.id == targetID }) else {
            return
        }
        manager.consumeLastOpenedSubfolderID(for: currentDirectoryID)
        proxy.scrollTo(targetID, anchor: .center)
    }
}
