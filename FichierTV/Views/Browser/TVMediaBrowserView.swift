//
//  TVMediaBrowserView.swift
//  FichierTV
//

import SwiftUI
import FichierKit

/// Browser view presenting a media source's contents in either a 4-column grid or a vertical list.
///
/// Features focusable Grid/List layout switching (persisted per source), sort dialog restricted to supported keys,
/// paginated loading with thumbnail cancellation, initial first-item focus, and focus restoration when returning from viewers.
public struct TVMediaBrowserView: View {
    public let source: any MediaSource
    public let folder: MediaSourceItem?

    @State private var viewModel: TVBrowserViewModel?
    @State private var showingSortDialog: Bool = false
    @FocusState private var focusedTarget: TVBrowserFocusTarget?
    @State private var hasAppliedInitialFocus: Bool = false
    @State private var lastPlayPauseTimestamp: Date = .distantPast
    @State private var scrollSourceID = UUID()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.fichierTheme) private var theme

    public init(source: any MediaSource, folder: MediaSourceItem?) {
        self.source = source
        self.folder = folder
        _viewModel = State(initialValue: nil)
    }

    init(viewModel: TVBrowserViewModel) {
        self.source = viewModel.source
        self.folder = viewModel.folder
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        Group {
            if let viewModel {
                browserStateContent(viewModel: viewModel)
            } else {
                loadingView
            }
        }
        .fichierAtmosphericBackground()
        .navigationTitle(folder?.name ?? source.displayName)
        .defaultFocus($focusedTarget, viewModel?.firstItemID.map { .item($0) })
        .onChange(of: viewModel?.firstItemID) { _, newFirstID in
            if !hasAppliedInitialFocus, let newFirstID {
                hasAppliedInitialFocus = true
                if focusedTarget == nil {
                    focusedTarget = .item(newFirstID)
                }
            }
        }
        .onChange(of: MediaDetailStore.shared.revision) { _, _ in
            if viewModel?.selectedSortKey == .duration || viewModel?.selectedSortKey == .resolution {
                viewModel?.applyCurrentSortToItems()
            }
        }
        .onChange(of: FavoritesManager.shared.favoriteIDs) { _, _ in
            if viewModel?.favoriteFilter != .all {
                viewModel?.applyCurrentSortToItems()
            }
        }
        .onChange(of: VideoPlaybackStore.shared.records) { _, _ in
            if viewModel?.watchFilter != .all {
                viewModel?.applyCurrentSortToItems()
            }
        }
        .task(id: browserIdentity) {
            let activeViewModel = resolveViewModel()
            if activeViewModel.items.isEmpty {
                await activeViewModel.loadInitial()
            } else {
                await activeViewModel.refreshSavedLayout()
                await activeViewModel.refreshSavedSortPreference()
            }
            if !hasAppliedInitialFocus, let firstID = activeViewModel.firstItemID {
                hasAppliedInitialFocus = true
                if focusedTarget == nil {
                    focusedTarget = .item(firstID)
                }
            }
        }
        .refreshable {
            await viewModel?.refreshCurrentFolder()
        }
        .onPlayPauseCommand {
            let now = Date()
            if now.timeIntervalSince(lastPlayPauseTimestamp) < 0.4 {
                viewModel?.toggleLayout()
            } else {
                focusedTarget = .optionsMenu
            }
            lastPlayPauseTimestamp = now
        }
    }

    // MARK: - View Model Lifecycle

    private var browserIdentity: String {
        "\(source.id)|\(folder?.id ?? "")|\(folder?.path ?? "")"
    }

    private func resolveViewModel() -> TVBrowserViewModel {
        if let existing = viewModel,
           existing.source.id == source.id,
           existing.folder?.id == folder?.id,
           existing.folder?.path == folder?.path {
            return existing
        }
        hasAppliedInitialFocus = false
        focusedTarget = nil
        showingSortDialog = false
        let created = TVBrowserViewModel(source: source, folder: folder)
        viewModel = created
        return created
    }

    // MARK: - Content States

    @ViewBuilder
    private func browserStateContent(viewModel: TVBrowserViewModel) -> some View {
        Group {
            if viewModel.isLoading && viewModel.items.isEmpty {
                loadingView
            } else if let error = viewModel.errorMessage, viewModel.items.isEmpty {
                TVErrorStateView(
                    message: error,
                    onRetry: {
                        Task { await viewModel.loadInitial(force: true) }
                    }
                )
            } else if viewModel.items.isEmpty && !viewModel.hasActiveFilters {
                TVEmptyStateView(
                    isShares: source.preferredLayout == .list,
                    onBack: { dismiss() }
                )
            } else {
                VStack(spacing: 0) {
                    browserControlsBar(viewModel: viewModel)
                        .focusSection()

                    if viewModel.items.isEmpty {
                        TVEmptyStateView(
                            isShares: false,
                            onBack: {
                                viewModel.searchText = ""
                                viewModel.favoriteFilter = .all
                                viewModel.watchFilter = .all
                            }
                        )
                    } else {
                        contentLayout(viewModel: viewModel)
                    }
                }
            }
        }
        .confirmationDialog(.Strings.galleryMenuSortBy, isPresented: $showingSortDialog, titleVisibility: .visible) {
            ForEach(orderedSortKeys, id: \.self) { key in
                Button {
                    viewModel.applySort(key: key)
                } label: {
                    Text(
                        viewModel.selectedSortKey == key
                            ? String(localized: .Strings.tvSortSelectedItemFormat(key.displayTitle))
                            : key.displayTitle
                    )
                }
            }

            Button {
                viewModel.toggleSortOrder()
            } label: {
                Text(
                    viewModel.selectedSortOrder == .ascending
                        ? .Strings.tvSortOrderAscendingToggle
                        : .Strings.tvSortOrderDescendingToggle
                )
            }

            Button(.Strings.commonCancel, role: .cancel) {}
        }
    }

    // MARK: - Layouts

    @ViewBuilder
    private func contentLayout(viewModel: TVBrowserViewModel) -> some View {
        Group {
            switch viewModel.selectedLayout {
            case .grid:
                gridLayout(viewModel: viewModel)
            case .list:
                listLayout(viewModel: viewModel)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: viewModel.selectedLayout)
    }

    @ViewBuilder
    private func gridLayout(viewModel: TVBrowserViewModel) -> some View {
        ScrollView {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 32), count: 6),
                spacing: 32
            ) {
                ForEach(viewModel.items) { item in
                    NavigationLink(value: destination(for: item, in: viewModel)) {
                        TVMediaGridItemView(item: item, siblingItems: viewModel.items)
                    }
                    .buttonStyle(TVMediaCardButtonStyle())
                    .focused($focusedTarget, equals: .item(item.id))
                    .contextMenu {
                        TVMediaItemContextMenu(
                            item: item,
                            selectedLayout: viewModel.selectedLayout,
                            onToggleLayout: { viewModel.toggleLayout() },
                            onShowSortDialog: { showingSortDialog = true }
                        )
                    }
                    .onAppear {
                        viewModel.onItemAppear(item: item)
                    }
                }
            }
            .padding(.horizontal, 48)
            .padding(.top, 20)
            .padding(.bottom, 48)
        }
    }

    @ViewBuilder
    private func listLayout(viewModel: TVBrowserViewModel) -> some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(viewModel.items) { item in
                    NavigationLink(value: destination(for: item, in: viewModel)) {
                        TVMediaListRowView(item: item, siblingItems: viewModel.items)
                    }
                    .buttonStyle(.card)
                    .focused($focusedTarget, equals: .item(item.id))
                    .contextMenu {
                        TVMediaItemContextMenu(
                            item: item,
                            selectedLayout: viewModel.selectedLayout,
                            onToggleLayout: { viewModel.toggleLayout() },
                            onShowSortDialog: { showingSortDialog = true }
                        )
                    }
                    .onAppear {
                        viewModel.onItemAppear(item: item)
                    }
                }
            }
            .padding(.horizontal, 60)
            .padding(.vertical, 20)
        }
    }

    @ViewBuilder
    private var loadingView: some View {
        ProgressView(.Strings.tvMediaLoadingItems)
            .font(.headline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Focusable Browser Controls Bar

    @ViewBuilder
    private func browserControlsBar(viewModel: TVBrowserViewModel) -> some View {
        HStack(spacing: 20) {
            browserOptionsMenu(viewModel: viewModel)

            browserSearchBar(viewModel: viewModel)

            Spacer()

            if viewModel.isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                let countText = String(localized: .Strings.tvMediaItemsCount(viewModel.items.count))
                let displayText = if let summary = viewModel.activeFilterSummary {
                    String(localized: .Strings.gallerySectionFilteredFormat(countText, summary))
                } else {
                    countText
                }
                Text(displayText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 60)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func browserSearchBar(viewModel: TVBrowserViewModel) -> some View {
        let searchBinding = Binding(
            get: { viewModel.searchText },
            set: { viewModel.searchText = $0 }
        )
        let hasQuery = !viewModel.searchText.isEmpty
        HStack(spacing: 12) {
            TextField(
                String(localized: .Strings.gallerySearchPrompt),
                text: searchBinding
            )
            .autocorrectionDisabled()
            .frame(maxWidth: 420)
            .foregroundStyle(hasQuery ? theme.onAccentDark : Color.primary)
            .background(
                hasQuery ? theme.tertiaryAccent : Color.clear,
                in: Capsule(style: .continuous)
            )
            .focused($focusedTarget, equals: .searchField)
            .accessibilityIdentifier("browser_search_field")

            if hasQuery {
                Button {
                    viewModel.searchText = ""
                    focusedTarget = .searchField
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(TVControlButtonStyle(isSelected: false))
                .focused($focusedTarget, equals: .clearSearch)
                .accessibilityLabel(Text(.Strings.commonCancel))
            }
        }
    }

    @ViewBuilder
    private func browserOptionsMenu(viewModel: TVBrowserViewModel) -> some View {
        Menu {
            Section(.Strings.galleryMenuLayout) {
                Button {
                    viewModel.setLayout(.grid)
                } label: {
                    Label(
                        String(localized: .Strings.tvMediaViewGrid),
                        systemImage: viewModel.selectedLayout == .grid ? "checkmark" : "square.grid.2x2"
                    )
                }

                Button {
                    viewModel.setLayout(.list)
                } label: {
                    Label(
                        String(localized: .Strings.tvMediaViewList),
                        systemImage: viewModel.selectedLayout == .list ? "checkmark" : "list.bullet"
                    )
                }
            }
            .tint(theme.accent)
            .foregroundStyle(theme.accent)

            Section(.Strings.galleryMenuSortBy) {
                ForEach(orderedSortKeys, id: \.self) { key in
                    Button {
                        viewModel.applySort(key: key)
                    } label: {
                        Label(
                            key.displayTitle,
                            systemImage: viewModel.selectedSortKey == key ? "checkmark" : "arrow.up.arrow.down"
                        )
                    }
                }
            }
            .tint(theme.secondaryAccent)
            .foregroundStyle(theme.secondaryAccent)

            Section {
                Button {
                    viewModel.toggleSortOrder()
                } label: {
                    Label(
                        viewModel.selectedSortOrder == .ascending
                            ? String(localized: .Strings.tvSortOrderAscendingToggle)
                            : String(localized: .Strings.tvSortOrderDescendingToggle),
                        systemImage: viewModel.selectedSortOrder == .ascending ? "arrow.up" : "arrow.down"
                    )
                }
            }
            .tint(theme.secondaryAccent)
            .foregroundStyle(theme.secondaryAccent)

            Section(.Strings.galleryMenuFilter) {
                Menu {
                    ForEach(FavoriteFilter.allCases) { filter in
                        Button {
                            viewModel.favoriteFilter = filter
                        } label: {
                            Label(
                                String(localized: filter.localizedTitle),
                                systemImage: viewModel.favoriteFilter == filter ? "checkmark" : filter.iconName
                            )
                        }
                    }
                } label: {
                    Label(
                        String(localized: .Strings.photosSmartAlbumFavorites),
                        systemImage: viewModel.favoriteFilter == .all ? "heart" : "heart.fill"
                    )
                }

                Menu {
                    ForEach(VideoWatchFilter.allCases) { filter in
                        Button {
                            viewModel.watchFilter = filter
                        } label: {
                            Label(
                                String(localized: filter.localizedTitle),
                                systemImage: viewModel.watchFilter == filter ? "checkmark" : filter.iconName
                            )
                        }
                    }
                } label: {
                    Label(
                        String(localized: .Strings.galleryFilterWatchStatus),
                        systemImage: viewModel.watchFilter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
                    )
                }
            }
            .tint(theme.tertiaryAccent)
            .foregroundStyle(theme.tertiaryAccent)

            #if DEBUG
            debugCacheMenuSection(viewModel: viewModel)
            #endif
        } label: {
            Label(
                String(localized: .Strings.tvBrowserMenuOptions),
                systemImage: "ellipsis.circle"
            )
        }
        .buttonStyle(TVControlButtonStyle(isSelected: false))
        .focused($focusedTarget, equals: .optionsMenu)
        .accessibilityLabel(Text(.Strings.tvBrowserMenuOptions))
        .accessibilityIdentifier("browser_options_menu")
    }

    #if DEBUG
    @ViewBuilder
    private func debugCacheMenuSection(viewModel: TVBrowserViewModel) -> some View {
        Section {
            Button(role: .destructive) {
                Task {
                    await MediaCacheManager.shared.clearAllCacheAsync()
                    await SMBImageLoader.shared.clearCache()
                    await SMBVideoThumbnailLoader.shared.clearCache()
                    await PhotoThumbnailLoader.shared.clearCache()
                    MediaDetailStore.shared.clearCache()
                    await viewModel.refreshCurrentFolder()
                }
            } label: {
                Label(String(localized: .Strings.galleryButtonClearCache), systemImage: "trash")
            }
        }
    }
    #endif

    private var orderedSortKeys: [MediaSortKey] {
        [MediaSortKey.name, .date, .size, .type, .kind, .resolution, .duration].filter { source.supportedSortKeys.contains($0) }
    }

    // MARK: - Destination Routing

    private func destination(for item: MediaSourceItem, in viewModel: TVBrowserViewModel) -> TVNavigationDestination {
        switch item.type {
        case .folder:
            return .browser(sourceID: source.id, folder: item)
        case .image:
            return .imageViewer(
                item: item,
                context: viewModel.items,
                pagination: viewModel.paginationContext
            )
        case .video:
            return .videoPlayer(
                item: item,
                context: viewModel.items,
                pagination: viewModel.paginationContext
            )
        case .audio:
            return .audioPlayer(
                item: item,
                context: viewModel.items,
                pagination: viewModel.paginationContext
            )
        }
    }
}
