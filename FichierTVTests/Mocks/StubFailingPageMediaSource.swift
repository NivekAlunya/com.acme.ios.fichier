//
//  StubFailingPageMediaSource.swift
//  FichierTVTests
//

import Foundation
import FichierKit

/// Test media source returning page 0 items and throwing an error on subsequent pages.
actor StubFailingPageMediaSource: MediaSource {
    let id: String
    let displayName: String = "Failing Page Source"
    let preferredLayout: MediaSourceLayout = .grid
    let supportedSortKeys: Set<MediaSortKey> = [.name]
    let pageZeroItems: [MediaSourceItem]

    private(set) var pageOneFetchCount: Int = 0

    init(id: String, pageZeroItems: [MediaSourceItem]) {
        self.id = id
        self.pageZeroItems = pageZeroItems
    }

    func fetchItems(
        in folder: MediaSourceItem?,
        sortBy: MediaSortKey,
        order: MediaSortOrder,
        page: Int,
        pageSize: Int
    ) async throws -> [MediaSourceItem] {
        if page == 0 {
            return Array(pageZeroItems.prefix(pageSize))
        }
        pageOneFetchCount += 1
        throw NSError(domain: "StubFailingPageMediaSource", code: 500)
    }
}
