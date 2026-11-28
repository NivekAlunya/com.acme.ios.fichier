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
    func testFavoritesAndWatchFilters() async {
        let uniqueSuffix = UUID().uuidString
        let folder = MediaSourceItem(id: "folder_\(uniqueSuffix)", name: "Subfolder", path: "/sub", type: .folder)
        let favWatchedVideo = MediaSourceItem(id: "vid_fav_watched_\(uniqueSuffix)", name: "A.mp4", path: "/a.mp4", type: .video)
        let unwatchedVideo = MediaSourceItem(id: "vid_unwatched_\(uniqueSuffix)", name: "B.mp4", path: "/b.mp4", type: .video)
        let favPhoto = MediaSourceItem(id: "img_fav_\(uniqueSuffix)", name: "C.jpg", path: "/c.jpg", type: .image)

        FavoritesManager.shared.toggleFavorite(favWatchedVideo)
        FavoritesManager.shared.toggleFavorite(favPhoto)
        VideoPlaybackStore.shared.markFinished(for: favWatchedVideo, duration: 120)
        defer {
            FavoritesManager.shared.toggleFavorite(favWatchedVideo)
            FavoritesManager.shared.toggleFavorite(favPhoto)
            VideoPlaybackStore.shared.clearPosition(for: favWatchedVideo)
        }

        let source = StubMediaSource(
            id: "filter_test_\(uniqueSuffix)",
            supportedSortKeys: [.name],
            items: [folder, favWatchedVideo, unwatchedVideo, favPhoto]
        )
        let viewModel = TVBrowserViewModel(source: source, folder: nil, preferenceStore: StubSortPreferenceStore())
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
}
