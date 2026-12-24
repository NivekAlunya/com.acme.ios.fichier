//
//  ThumbnailVersionToken.swift
//  fichier
//

import Foundation
import Observation

/// Per-item `@Observable` revision token so invalidating or upgrading one thumbnail
/// only re-evaluates that item's `MediaThumbnailView` instead of every visible grid cell.
@Observable
@MainActor
public final class ThumbnailVersionToken {
    /// Monotonically incremented whenever the owning item's thumbnail changes.
    public var version: Int

    public init(version: Int = 0) {
        self.version = version
    }
}
