//
//  TVBrowserFilterTests.swift
//  FichierTVTests
//

import Foundation
import Testing
@testable import FichierTV
import FichierKit

@Suite("TVBrowserViewModel Filter Tests")
@MainActor
struct TVBrowserFilterTests {
    @Test("Filters items by favorites only and watch status while preserving folders")
    func testFavoritesAndWatchFilters() async throws {
        let uniqueSuffix = UUID().uuidString
        let suiteName = "TVBrowserFilterTests_\(uniqueSuffix)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let favoritesManager = FavoritesManager(userDefaults: defaults)
        let playbackStore = VideoPlaybackStore(userDefaults: defaults)
        let folder = MediaSourceItem(id: "folder_\(uniqueSuffix)", name: "Subfolder", path: "/sub", type: .folder)
        let favWatchedVideo = MediaSourceItem(id: "vid_fav_watched_\(uniqueSuffix)", name: "A.mp4", path: "/a.mp4", type: .video)
        let unwatchedVideo = MediaSourceItem(id: "vid_unwatched_\(uniqueSuffix)", name: "B.mp4", path: "/b.mp4", type: .video)
        let favPhoto = MediaSourceItem(id: "img_fav_\(uniqueSuffix)", name: "C.jpg", path: "/c.jpg", type: .image)

        favoritesManager.toggleFavorite(favWatchedVideo)
        favoritesManager.toggleFavorite(favPhoto)
        playbackStore.markFinished(for: favWatchedVideo, duration: 120)

        let source = StubMediaSource(
            id: "filter_test_\(uniqueSuffix)",
            supportedSortKeys: [.name],
            items: [folder, favWatchedVideo, unwatchedVideo, favPhoto]
        )
        let viewModel = TVBrowserViewModel(
            source: source,
            folder: nil,
            preferenceStore: StubSortPreferenceStore(),
            favoritesManager: favoritesManager,
            playbackStore: playbackStore
        )
        await viewModel.loadInitial()
        #expect(viewModel.items.count == 4)

        viewModel.favoriteFilter = .favorites
        #expect(viewModel.items.map(\.id) == [folder.id, favWatchedVideo.id, favPhoto.id])
        #expect(viewModel.activeFilterSummary != nil)

        viewModel.watchFilter = .watched
        #expect(viewModel.items.map(\.id) == [folder.id, favWatchedVideo.id])

        viewModel.favoriteFilter = .notFavorites
        viewModel.watchFilter = .all
        #expect(viewModel.items.map(\.id) == [folder.id, unwatchedVideo.id])

        viewModel.favoriteFilter = .all
        viewModel.watchFilter = .unwatched
        #expect(viewModel.items.map(\.id) == [folder.id, unwatchedVideo.id])

        viewModel.watchFilter = .all
        #expect(viewModel.items.count == 4)
        #expect(viewModel.activeFilterSummary == nil)
    }

    @Test("Filters folders and media items by searchText and composes with other filters")
    func testSearchTextFiltering() async throws {
        let uniqueSuffix = UUID().uuidString
        let suiteName = "TVBrowserSearchFilterTests_\(uniqueSuffix)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let favoritesManager = FavoritesManager(userDefaults: defaults)
        let playbackStore = VideoPlaybackStore(userDefaults: defaults)
        let matchingFolder = MediaSourceItem(id: "folder_match_\(uniqueSuffix)", name: "Vacation Photos", path: "/vacation", type: .folder)
        let otherFolder = MediaSourceItem(id: "folder_other_\(uniqueSuffix)", name: "Archive", path: "/archive", type: .folder)
        let favMatchingVideo = MediaSourceItem(id: "vid_match_fav_\(uniqueSuffix)", name: "vacation_clip.mp4", path: "/vacation.mp4", type: .video)
        let otherVideo = MediaSourceItem(id: "vid_other_\(uniqueSuffix)", name: "work_meeting.mp4", path: "/work.mp4", type: .video)

        favoritesManager.toggleFavorite(favMatchingVideo)

        let source = StubMediaSource(
            id: "search_test_\(uniqueSuffix)",
            supportedSortKeys: [.name],
            items: [matchingFolder, otherFolder, favMatchingVideo, otherVideo]
        )
        let viewModel = TVBrowserViewModel(
            source: source,
            folder: nil,
            preferenceStore: StubSortPreferenceStore(),
            favoritesManager: favoritesManager,
            playbackStore: playbackStore
        )
        await viewModel.loadInitial()
        #expect(viewModel.items.count == 4)
        #expect(!viewModel.hasActiveFilters)

        viewModel.searchText = "  vacation "
        #expect(viewModel.hasActiveFilters)
        #expect(viewModel.items.map(\.id) == [matchingFolder.id, favMatchingVideo.id])

        viewModel.favoriteFilter = .notFavorites
        #expect(viewModel.items.map(\.id) == [matchingFolder.id])

        viewModel.searchText = ""
        viewModel.favoriteFilter = .all
        #expect(!viewModel.hasActiveFilters)
        #expect(viewModel.items.count == 4)
    }

    @Test("Auto-fetches remaining pages in background and when search/filters are used")
    func testAutoPaginationFindsItemsBeyondFirstPage() async throws {
        let uniqueSuffix = UUID().uuidString
        let suiteName = "TVBrowserAutoPaginationTests_\(uniqueSuffix)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let items = (0..<55).map { index in
            MediaSourceItem(
                id: "page_item_\(index)_\(uniqueSuffix)",
                name: index == 50 ? "HiddenGem_\(uniqueSuffix).mp4" : String(format: "Item_%02d.mp4", index),
                path: "/item_\(index).mp4",
                type: .video
            )
        }
        let source = StubMediaSource(
            id: "auto_page_\(uniqueSuffix)",
            supportedSortKeys: [.name],
            items: items
        )
        let viewModel = TVBrowserViewModel(
            source: source,
            folder: nil,
            preferenceStore: StubSortPreferenceStore(),
            favoritesManager: FavoritesManager(userDefaults: defaults),
            playbackStore: VideoPlaybackStore(userDefaults: defaults)
        )

        await viewModel.loadInitial()
        #expect(viewModel.items.count == 40)

        viewModel.searchText = "HiddenGem"
        for _ in 0..<20 {
            if !viewModel.canLoadMore && viewModel.items.count == 1 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(!viewModel.canLoadMore)
        #expect(viewModel.items.map(\.name) == ["HiddenGem_\(uniqueSuffix).mp4"])
    }

    @Test("Background pagination stops cleanly when page 2 fetch throws")
    func testBackgroundPaginationStopsOnFetchError() async throws {
        let uniqueSuffix = UUID().uuidString
        let suiteName = "TVBrowserFailingPageTests_\(uniqueSuffix)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let pageZeroItems = (0..<40).map { index in
            MediaSourceItem(
                id: "fail_item_\(index)_\(uniqueSuffix)",
                name: String(format: "Item_%02d.mp4", index),
                path: "/item_\(index).mp4",
                type: .video
            )
        }
        let source = StubFailingPageMediaSource(id: "fail_source_\(uniqueSuffix)", pageZeroItems: pageZeroItems)
        let viewModel = TVBrowserViewModel(
            source: source,
            folder: nil,
            preferenceStore: StubSortPreferenceStore(),
            favoritesManager: FavoritesManager(userDefaults: defaults),
            playbackStore: VideoPlaybackStore(userDefaults: defaults)
        )

        await viewModel.loadInitial()
        try await Task.sleep(for: .milliseconds(150))

        #expect(await source.pageOneFetchCount == 1)
        #expect(viewModel.items.count == 40)
    }
}
