//
//  MediaGridView+ToolbarAndGestures.swift
//  fichier
//

import SwiftUI
import FichierKit

extension MediaGridView {
    // MARK: - Pinch Gesture & Zoom Mechanics

    /// Simultaneous magnification gesture enabling fluid scaling between thumbnail sizes and list view.
    #if !os(tvOS)
    var pinchGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let scale = value.magnification
                let ratio = scale / lastPinchScale

                let now = Date()
                guard now.timeIntervalSince(lastPinchTime) >= Self.pinchCooldownSeconds else { return }

                if ratio > Self.pinchZoomInRatioThreshold {
                    zoomIn()
                    lastPinchScale = scale
                    lastPinchTime = now
                } else if ratio < Self.pinchZoomOutRatioThreshold {
                    zoomOut()
                    lastPinchScale = scale
                    lastPinchTime = now
                }
            }
            .onEnded { _ in
                lastPinchScale = 1.0
            }
    }
    #endif

    /// Steps up the zoom level: List -> Compact -> Medium -> Large.
    private func zoomIn() {
        if viewMode == .list {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) {
                viewMode = .grid
                gridSize = .compact
            }
            AppHapticFeedback.medium()
            return
        }

        switch gridSize {
        case .compact:
            $gridSize.animation(.spring(response: 0.38, dampingFraction: 0.8)).wrappedValue = .medium
            AppHapticFeedback.medium()
        case .medium:
            $gridSize.animation(.spring(response: 0.38, dampingFraction: 0.8)).wrappedValue = .large
            AppHapticFeedback.medium()
        case .large:
            break
        }
    }

    /// Steps down the zoom level: Large -> Medium -> Compact -> List.
    private func zoomOut() {
        if viewMode == .list {
            return
        }

        switch gridSize {
        case .large:
            $gridSize.animation(.spring(response: 0.38, dampingFraction: 0.8)).wrappedValue = .medium
            AppHapticFeedback.medium()
        case .medium:
            $gridSize.animation(.spring(response: 0.38, dampingFraction: 0.8)).wrappedValue = .compact
            AppHapticFeedback.medium()
        case .compact:
            withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) {
                viewMode = .list
            }
            AppHapticFeedback.medium()
        }
    }

    // MARK: - Toolbar Content

    @ToolbarContentBuilder
    func galleryToolbarContent(displayPictures: [MediaItem], hasImages: Bool) -> some ToolbarContent {
        if viewModel.isSelectionMode {
            ToolbarItem(placement: .topBarLeading) {
                Button(viewModel.selectedItems.count == displayPictures.count && !displayPictures.isEmpty ? .Strings.galleryButtonDeselectAll : .Strings.galleryButtonSelectAll) {
                    viewModel.toggleAllSelection(for: displayPictures)
                }
            }

            ToolbarItem(placement: .principal) {
                Text(viewModel.selectedItems.isEmpty ? .Strings.gallerySelectionPrompt : .Strings.gallerySelectionCount(viewModel.selectedItems.count))
                    .font(.headline)
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button(.Strings.commonDone) {
                    withAnimation {
                        viewModel.isSelectionMode = false
                        viewModel.selectedItems.removeAll()
                    }
                }
                .font(.body.bold())
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                navigationToolbarButtons(displayPictures: displayPictures)
            }
        }
    }

    @ViewBuilder
    private func navigationToolbarButtons(displayPictures: [MediaItem]) -> some View {
        HStack(spacing: 8) {
            Button {
                if let parent = viewModel.manager.parentFolder {
                    navigateToFolder(parent)
                }
            } label: {
                Image(systemName: "arrow.up.folder")
                    .fontWeight(.semibold)
                    .foregroundColor(viewModel.manager.parentFolder != nil ? theme.accent : .secondary.opacity(0.35))
            }
            .tint(theme.accent)
            .disabled(viewModel.manager.parentFolder == nil)
            .accessibilityLabel(parentFolderAccessibilityLabel)

            if viewModel.manager.canManageCurrentFolder {
                Button {
                    viewModel.newFolderName = ""
                    viewModel.isShowingNewFolderAlert = true
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .fontWeight(.semibold)
                        .foregroundColor(theme.accent)
                }
                .tint(theme.accent)
                .accessibilityLabel(Text(.Strings.commonNewFolder))
            }

            if !displayPictures.isEmpty {
                Button {
                    withAnimation {
                        viewModel.isSelectionMode = true
                    }
                } label: {
                    Image(systemName: viewMode.selectionIconName)
                        .foregroundStyle(theme.secondaryAccent)
                }
                .tint(theme.secondaryAccent)
                .accessibilityLabel(.Strings.galleryButtonSelect)
            }

            layoutAndFilterMenu

            Button {
                Task { await viewModel.manager.refreshCurrentFolder() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
        }
        .padding(.horizontal)
    }

    private var layoutAndFilterMenu: some View {
        Menu {
            Section(.Strings.galleryMenuLayout) {
                Picker(.Strings.galleryMenuViewMode, selection: $viewMode.animation(.spring(response: 0.38, dampingFraction: 0.8))) {
                    Label(.Strings.galleryViewModeGrid, systemImage: "square.grid.2x2").tag(ViewMode.grid)
                    Label(.Strings.galleryViewModeList, systemImage: "list.bullet").tag(ViewMode.list)
                }
            }
            .tint(theme.accent)
            .foregroundStyle(theme.accent)

            if viewMode == .grid {
                Section(.Strings.galleryMenuGridDensity) {
                    Picker(.Strings.galleryPickerGridSize, selection: $gridSize.animation(.spring(response: 0.38, dampingFraction: 0.8))) {
                        ForEach(GridSize.allCases) { size in
                            Label(size.localizedTitle, systemImage: size.iconName).tag(size)
                        }
                    }
                }
                .tint(theme.accent)
                .foregroundStyle(theme.accent)
            }

            filterMenuSection

            Section(.Strings.galleryMenuSortBy) {
                Picker(.Strings.galleryMenuSortBy, selection: $sortOption) {
                    ForEach(SortOption.allCases) { option in
                        Label(option.localizedTitle, systemImage: option.iconName).tag(option)
                    }
                }
            }
            .tint(theme.secondaryAccent)
            .foregroundStyle(theme.secondaryAccent)

            Section(.Strings.galleryMenuSlideshow) {
                Picker(.Strings.slideshowPickerTransition, selection: $transitionStyle) {
                    ForEach(SlideshowTransitionStyle.allCases) { style in
                        Label(style.localizedTitle, systemImage: style.iconName).tag(style)
                    }
                }

                SlideshowDurationPickerView(selection: $slideshowInterval)
            }
            .tint(theme.accent)
            .foregroundStyle(theme.accent)

            Section(String(localized: .Strings.gallerySectionDiskCache(viewModel.manager.mediaCacheSize))) {
                Button(role: .destructive) {
                    viewModel.manager.clearMediaCache()
                } label: {
                    Label(.Strings.galleryButtonClearCache, systemImage: "trash")
                }
            }

            #if DEBUG
            Section(.Strings.galleryDebugSection) {
                Button(role: .destructive) {
                    Task {
                        await viewModel.manager.invalidateCurrentFolderThumbnails()
                        viewModel.thumbnailReloadToken = UUID()
                    }
                } label: {
                    Label(.Strings.galleryDebugInvalidateThumbnails, systemImage: "arrow.triangle.2.circlepath.circle")
                }
            }
            #endif
        } label: {
            Image(systemName: (viewModel.mediaFilter != .all || viewModel.favoriteFilter != .all || viewModel.watchFilter != .all) ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .foregroundStyle(theme.tertiaryAccent)
        }
        .tint(theme.tertiaryAccent)
    }
}
