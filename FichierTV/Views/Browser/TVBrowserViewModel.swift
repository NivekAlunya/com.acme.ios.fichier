//
//  TVBrowserViewModel.swift
//  FichierTV
//

import Foundation
import Observation
import FichierKit

/// State coordinator managing paginated media fetching, sort & layout preference persistence, and focus tracking.
@Observable
@MainActor
public final class TVBrowserViewModel {
    public let source: any MediaSource
    public let folder: MediaSourceItem?

    public private(set) var items: [MediaSourceItem] = []
    private var allItems: [MediaSourceItem] = []
    public private(set) var isLoading: Bool = false
    public private(set) var isPaginating: Bool = false
    public private(set) var errorMessage: String?
    public private(set) var canLoadMore: Bool = true

    public var selectedSortKey: MediaSortKey
    public var selectedSortOrder: MediaSortOrder = .ascending
    public private(set) var selectedLayout: MediaSourceLayout
    public var favoriteFilter: FavoriteFilter = .all {
        didSet {
            applyCurrentSortToItems()
        }
    }
    public var watchFilter: VideoWatchFilter = .all {
        didSet {
            applyCurrentSortToItems()
        }
    }

    public var hasActiveFilters: Bool {
        favoriteFilter != .all || watchFilter != .all
    }

    public var activeFilterSummary: String? {
        var labels: [String] = []
        if favoriteFilter != .all {
            labels.append(String(localized: favoriteFilter.localizedTitle))
        }
        if watchFilter != .all {
            labels.append(String(localized: watchFilter.localizedTitle))
        }
        return labels.isEmpty ? nil : labels.joined(separator: " • ")
    }

    private let preferenceStore: any MediaSortPreferenceStoreProtocol
    private let layoutPreferenceStore: any MediaLayoutPreferenceStoreProtocol
    private var hasLoadedSavedPreference: Bool = false
    private var hasLoadedSavedLayout: Bool = false
    private var hasUserChangedSort: Bool = false
    private var hasUserChangedLayout: Bool = false
    private var currentPage: Int = 0
    private var loadGeneration: Int = 0
    private let pageSize: Int = 40
    private var prefetchTask: Task<Void, Never>?

    public var firstItemID: String? {
        items.first?.id
    }

    /// Pagination metadata allowing pushed media viewers to fetch remaining pages from the source.
    public var paginationContext: TVViewerPaginationContext {
        TVViewerPaginationContext(
            sourceID: source.id,
            folder: folder,
            sortKey: selectedSortKey,
            sortOrder: selectedSortOrder,
            nextPage: currentPage + 1,
            canLoadMore: canLoadMore,
            pageSize: pageSize
        )
    }

    public init(
        source: any MediaSource,
        folder: MediaSourceItem?,
        preferenceStore: any MediaSortPreferenceStoreProtocol = DefaultMediaSortPreferenceStore.shared,
        layoutPreferenceStore: any MediaLayoutPreferenceStoreProtocol = DefaultMediaLayoutPreferenceStore.shared
    ) {
        self.source = source
        self.folder = folder
        self.preferenceStore = preferenceStore
        self.layoutPreferenceStore = layoutPreferenceStore
        self.selectedLayout = source.preferredLayout

        // Default to filename ascending (.name) on all screens displaying files or folders
        if source.supportedSortKeys.contains(.name) {
            self.selectedSortKey = .name
            self.selectedSortOrder = .ascending
        } else {
            self.selectedSortKey = source.supportedSortKeys.first ?? .name
            self.selectedSortOrder = .ascending
        }
    }

    isolated deinit {
        prefetchTask?.cancel()
    }

    /// Fetches the initial page of items, loading persisted sort and layout preferences first.
    public func loadInitial(force: Bool = false) async {
        guard force || !isLoading else { return }
        let activeGeneration = advanceGenerationForReload()
        defer {
            if activeGeneration == self.loadGeneration {
                self.isLoading = false
            }
        }
        errorMessage = nil
        currentPage = 0
        canLoadMore = true

        if !hasLoadedSavedPreference {
            hasLoadedSavedPreference = true
            if let saved = await preferenceStore.preference(for: source.id),
               activeGeneration == self.loadGeneration,
               !hasUserChangedSort,
               source.supportedSortKeys.contains(saved.key) {
                self.selectedSortKey = saved.key
                self.selectedSortOrder = saved.order
            }
        }
        guard activeGeneration == self.loadGeneration, !Task.isCancelled else { return }

        if !hasLoadedSavedLayout {
            hasLoadedSavedLayout = true
            if let savedLayout = await layoutPreferenceStore.layout(for: source.id),
               activeGeneration == self.loadGeneration,
               !hasUserChangedLayout {
                self.selectedLayout = savedLayout
            }
        }
        guard activeGeneration == self.loadGeneration, !Task.isCancelled else { return }

        do {
            let fetched = try await source.fetchItems(
                in: folder,
                sortBy: selectedSortKey,
                order: selectedSortOrder,
                page: 0,
                pageSize: pageSize
            )
            guard activeGeneration == self.loadGeneration, !Task.isCancelled else { return }
            self.allItems = fetched
            applyCurrentSortToItems()
            self.canLoadMore = fetched.count >= pageSize
            prefetchMetadataForSorting()
        } catch is CancellationError {
            return
        } catch {
            guard activeGeneration == self.loadGeneration, !Task.isCancelled else { return }
            self.errorMessage = error.localizedDescription
        }
    }

    /// Loads the subsequent page of media items if more exist.
    public func loadNextPage() async {
        guard !isLoading, !isPaginating, canLoadMore else { return }
        let activeGeneration = loadGeneration
        isPaginating = true
        defer {
            if activeGeneration == self.loadGeneration {
                self.isPaginating = false
            }
        }
        let nextPage = currentPage + 1

        do {
            let fetched = try await source.fetchItems(
                in: folder,
                sortBy: selectedSortKey,
                order: selectedSortOrder,
                page: nextPage,
                pageSize: pageSize
            )
            guard activeGeneration == self.loadGeneration, !Task.isCancelled else { return }

            if fetched.isEmpty {
                self.canLoadMore = false
            } else {
                self.allItems.append(contentsOf: fetched)
                self.currentPage = nextPage
                applyCurrentSortToItems()
                self.canLoadMore = fetched.count >= pageSize
                prefetchMetadataForSorting()
            }
        } catch {
            // Leave existing items intact on stale, cancelled, or failed pagination;
            // defer clears `isPaginating` when this generation is still active.
        }
    }

    /// Triggers pagination when approaching the trailing items in the collection.
    public func onItemAppear(item: MediaSourceItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        onItemAppear(at: index)
    }

    /// Triggers pagination when approaching the trailing items in the collection.
    public func onItemAppear(at index: Int) {
        guard !isLoading, !isPaginating, canLoadMore,
              index >= 0, index < items.count,
              index >= items.count - 8 else {
            return
        }
        Task {
            await loadNextPage()
        }
    }

    /// Changes sort key, persists preference per source, and refreshes data.
    public func applySort(key: MediaSortKey) {
        hasUserChangedSort = true
        hasLoadedSavedPreference = true
        guard key != selectedSortKey else { return }
        selectedSortKey = key
        applyCurrentSortToItems()
        let expectedGeneration = advanceGenerationForReload()
        let preference = MediaSortPreference(key: selectedSortKey, order: selectedSortOrder)
        Task {
            await preferenceStore.savePreference(preference, for: source.id)
            guard expectedGeneration == self.loadGeneration else { return }
            await loadInitial(force: true)
        }
    }

    /// Toggles sort direction, persists preference per source, and refreshes data.
    public func toggleSortOrder() {
        hasUserChangedSort = true
        hasLoadedSavedPreference = true
        selectedSortOrder = (selectedSortOrder == .ascending) ? .descending : .ascending
        applyCurrentSortToItems()
        let expectedGeneration = advanceGenerationForReload()
        let preference = MediaSortPreference(key: selectedSortKey, order: selectedSortOrder)
        Task {
            await preferenceStore.savePreference(preference, for: source.id)
            guard expectedGeneration == self.loadGeneration else { return }
            await loadInitial(force: true)
        }
    }

    /// Re-evaluates active filters and sorting in memory using current sort key, order, and resolved metadata.
    public func applyCurrentSortToItems() {
        let filtered = allItems.filter { item in
            guard item.type != .folder else { return true }
            switch favoriteFilter {
            case .all:
                break
            case .favorites:
                if !FavoritesManager.shared.isFavorite(item) { return false }
            case .notFavorites:
                if FavoritesManager.shared.isFavorite(item) { return false }
            }
            switch watchFilter {
            case .all:
                return true
            case .watched:
                return item.type == .video && VideoPlaybackStore.shared.status(for: item) == .finished
            case .unwatched:
                return item.type == .video && VideoPlaybackStore.shared.status(for: item) != .finished
            }
        }
        self.items = MediaSourceItemSortComparator.sortFoldersFirst(
            filtered,
            sortBy: selectedSortKey,
            order: selectedSortOrder,
            detailResolver: { id in
                let res = MediaDetailStore.shared.resolution(for: id)
                let dur = VideoPlaybackStore.shared.records[id]?.duration ?? MediaDetailStore.shared.duration(for: id)
                return (res, dur)
            }
        )
    }

    /// Proactively probes duration and resolution metadata for sorting when key requires details.
    public func prefetchMetadataForSorting() {
        guard selectedSortKey == .duration || selectedSortKey == .resolution else { return }
        prefetchTask?.cancel()
        let itemsToProbe = items.filter { $0.type != .folder }
        prefetchTask = Task { [weak self] in
            for item in itemsToProbe {
                if Task.isCancelled || self == nil { break }
                _ = await MediaDetailStore.shared.resolveDetail(for: item)
            }
            guard !Task.isCancelled, let self else { return }
            self.applyCurrentSortToItems()
        }
    }

    /// Updates the visual presentation layout (`grid` or `list`) and persists preference per source.
    public func setLayout(_ layout: MediaSourceLayout) {
        hasUserChangedLayout = true
        hasLoadedSavedLayout = true
        guard layout != selectedLayout else { return }
        selectedLayout = layout
        Task {
            await layoutPreferenceStore.saveLayout(layout, for: source.id)
        }
    }

    /// Toggles the visual presentation layout between grid and list and persists preference per source.
    public func toggleLayout() {
        setLayout(selectedLayout.toggled)
    }

    /// Refreshes `selectedLayout` from the persisted per-source store (used when popping back from child folders).
    public func refreshSavedLayout() async {
        if let saved = await layoutPreferenceStore.layout(for: source.id), saved != selectedLayout {
            self.selectedLayout = saved
        }
    }

    /// Refreshes sort preferences from the persisted per-source store and reloads if changed in a child folder.
    public func refreshSavedSortPreference() async {
        let generationBeforeFetch = loadGeneration
        if let saved = await preferenceStore.preference(for: source.id),
           generationBeforeFetch == self.loadGeneration,
           source.supportedSortKeys.contains(saved.key),
           saved.key != selectedSortKey || saved.order != selectedSortOrder {
            self.selectedSortKey = saved.key
            self.selectedSortOrder = saved.order
            await loadInitial(force: true)
        }
    }

    /// Explicitly reloads the current folder contents, bypassing caches and resetting pagination.
    public func reload() async {
        await loadInitial(force: true)
    }

    /// Refreshes the directory listing if a mutation occurred or when returning to this browser view.
    public func refreshCurrentFolder() async {
        await loadInitial(force: true)
    }

    private func advanceGenerationForReload() -> Int {
        loadGeneration += 1
        prefetchTask?.cancel()
        isLoading = true
        isPaginating = false
        return loadGeneration
    }
}
