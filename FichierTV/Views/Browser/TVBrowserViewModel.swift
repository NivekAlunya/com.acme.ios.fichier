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
    public var searchText: String = "" {
        didSet {
            applyFiltersToSortedItems()
            triggerImmediatePaginationIfFiltering()
        }
    }
    public var favoriteFilter: FavoriteFilter = .all {
        didSet {
            applyFiltersToSortedItems()
            triggerImmediatePaginationIfFiltering()
        }
    }
    public var watchFilter: VideoWatchFilter = .all {
        didSet {
            applyFiltersToSortedItems()
            triggerImmediatePaginationIfFiltering()
        }
    }

    private var trimmedSearchQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var hasActiveFilters: Bool {
        !trimmedSearchQuery.isEmpty || favoriteFilter != .all || watchFilter != .all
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
    private let favoritesManager: any FavoritesManagerProtocol
    private let playbackStore: VideoPlaybackStore
    private var hasLoadedSavedPreference: Bool = false
    private var hasLoadedSavedLayout: Bool = false
    private var hasUserChangedSort: Bool = false
    private var hasUserChangedLayout: Bool = false
    private var currentPage: Int = 0
    private var loadGeneration: Int = 0
    private let pageSize: Int = 40
    private var prefetchTask: Task<Void, Never>?
    private var backgroundPageTask: Task<Void, Never>?
    private var backgroundThumbnailTask: Task<Void, Never>?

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
        layoutPreferenceStore: any MediaLayoutPreferenceStoreProtocol = DefaultMediaLayoutPreferenceStore.shared,
        favoritesManager: any FavoritesManagerProtocol = FavoritesManager.shared,
        playbackStore: VideoPlaybackStore = .shared
    ) {
        self.source = source
        self.folder = folder
        self.preferenceStore = preferenceStore
        self.layoutPreferenceStore = layoutPreferenceStore
        self.favoritesManager = favoritesManager
        self.playbackStore = playbackStore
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
        backgroundPageTask?.cancel()
        backgroundThumbnailTask?.cancel()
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

        await loadInitialSortPreferenceIfNeeded(activeGeneration: activeGeneration)
        guard activeGeneration == self.loadGeneration, !Task.isCancelled else { return }

        await loadInitialLayoutPreferenceIfNeeded(activeGeneration: activeGeneration)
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
            startBackgroundPaginationIfNeeded(generation: activeGeneration, immediate: hasActiveFilters)
            scheduleBackgroundThumbnailPrefetch(generation: activeGeneration)
        } catch is CancellationError {
            return
        } catch {
            guard activeGeneration == self.loadGeneration, !Task.isCancelled else { return }
            self.errorMessage = error.localizedDescription
        }
    }

    private func loadInitialSortPreferenceIfNeeded(activeGeneration: Int) async {
        guard !hasLoadedSavedPreference else { return }
        hasLoadedSavedPreference = true
        if let saved = await preferenceStore.preference(for: source.id),
           activeGeneration == self.loadGeneration,
           !hasUserChangedSort,
           source.supportedSortKeys.contains(saved.key) {
            self.selectedSortKey = saved.key
            self.selectedSortOrder = saved.order
        }
    }

    private func loadInitialLayoutPreferenceIfNeeded(activeGeneration: Int) async {
        guard !hasLoadedSavedLayout else { return }
        hasLoadedSavedLayout = true
        if let savedLayout = await layoutPreferenceStore.layout(for: source.id),
           activeGeneration == self.loadGeneration,
           !hasUserChangedLayout {
            self.selectedLayout = savedLayout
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

    /// Re-sorts `allItems` using the current sort key, order, and resolved metadata, then applies active filters.
    public func applyCurrentSortToItems() {
        self.allItems = MediaSourceItemSortComparator.sortFoldersFirst(
            self.allItems,
            sortBy: selectedSortKey,
            order: selectedSortOrder,
            detailResolver: { [playbackStore] id in
                let res = MediaDetailStore.shared.resolution(for: id)
                let dur = playbackStore.records[id]?.duration ?? MediaDetailStore.shared.duration(for: id)
                return (res, dur)
            }
        )
        applyFiltersToSortedItems()
    }

    /// Filters the pre-sorted `allItems` list by search query, favorite status, and watch status without re-sorting.
    private func applyFiltersToSortedItems() {
        let query = trimmedSearchQuery
        self.items = allItems.filter { item in
            if !query.isEmpty && !item.name.localizedCaseInsensitiveContains(query) {
                return false
            }
            guard item.type != .folder else { return true }
            switch favoriteFilter {
            case .all:
                break
            case .favorites:
                if !favoritesManager.isFavorite(item) { return false }
            case .notFavorites:
                if favoritesManager.isFavorite(item) { return false }
            }
            switch watchFilter {
            case .all:
                return true
            case .watched:
                return item.type == .video && playbackStore.isFinished(for: item)
            case .unwatched:
                return item.type == .video && !playbackStore.isFinished(for: item)
            }
        }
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
        backgroundPageTask?.cancel()
        backgroundPageTask = nil
        backgroundThumbnailTask?.cancel()
        backgroundThumbnailTask = nil
        isLoading = true
        isPaginating = false
        return loadGeneration
    }

    private func triggerImmediatePaginationIfFiltering() {
        guard hasActiveFilters, canLoadMore, !isLoading, backgroundPageTask == nil else { return }
        startBackgroundPaginationIfNeeded(generation: loadGeneration, immediate: true)
    }

    private func startBackgroundPaginationIfNeeded(generation: Int, immediate: Bool) {
        guard canLoadMore else { return }
        backgroundPageTask?.cancel()
        backgroundPageTask = Task { [weak self] in
            defer {
                if let self, generation == self.loadGeneration {
                    self.backgroundPageTask = nil
                }
            }
            if !immediate {
                try? await Task.sleep(for: .milliseconds(50))
            }
            while let self,
                  !Task.isCancelled,
                  generation == self.loadGeneration,
                  self.canLoadMore {
                if self.isPaginating {
                    try? await Task.sleep(for: .milliseconds(50))
                    continue
                }
                let previousPage = self.currentPage
                await self.loadNextPage()
                guard self.currentPage > previousPage else { break }
                await Task.yield()
            }
        }
    }

    private func scheduleBackgroundThumbnailPrefetch(generation: Int) {
        backgroundThumbnailTask?.cancel()
        let candidates = allItems.filter { $0.type == .image || $0.type == .video }
        guard !candidates.isEmpty else { return }

        backgroundThumbnailTask = Task(priority: .background) { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, !Task.isCancelled, generation == self.loadGeneration else { return }

            let targetSize = CGSize(width: 380, height: 260)
            for item in candidates {
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                if item.phAssetIdentifier != nil { continue }

                await ThumbnailPrefetchCoordinator.shared.waitUntilIdleForBackground()
                guard !Task.isCancelled, generation == self.loadGeneration else { return }

                if item.type == .image {
                    if let sourceID = item.sourceID, let share = item.smbShare, let path = item.smbPath {
                        let alreadyCached = await SMBImageLoader.shared.hasCachedThumbnail(
                            sourceID: sourceID,
                            share: share,
                            path: path,
                            fileName: item.name,
                            fileSize: item.size,
                            modifiedDate: item.modifiedDate,
                            targetSize: targetSize
                        )
                        if alreadyCached { continue }
                        _ = await SMBImageLoader.shared.loadThumbnail(
                            sourceID: sourceID,
                            share: share,
                            path: path,
                            fileName: item.name,
                            fileSize: item.size,
                            modifiedDate: item.modifiedDate,
                            targetSize: targetSize
                        )
                    }
                } else if item.type == .video {
                    if let sourceID = item.sourceID, let share = item.smbShare, let path = item.smbPath {
                        let alreadyCached = await SMBVideoThumbnailLoader.shared.hasCachedThumbnail(
                            sourceID: sourceID,
                            share: share,
                            path: path,
                            fileName: item.name,
                            fileSize: item.size,
                            modifiedDate: item.modifiedDate,
                            targetSize: targetSize
                        )
                        if alreadyCached { continue }
                        _ = await SMBVideoThumbnailLoader.shared.loadThumbnail(
                            sourceID: sourceID,
                            share: share,
                            path: path,
                            fileName: item.name,
                            fileSize: item.size,
                            modifiedDate: item.modifiedDate,
                            targetSize: targetSize,
                            itemID: item.id
                        )
                    }
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }
}
