//
//  ThumbnailTaskKey.swift
//  fichier
//

import Foundation

/// Value-type task identity combining a media item ID and its thumbnail version
/// to avoid per-render string interpolation in SwiftUI `.task(id:)`.
struct ThumbnailTaskKey: Hashable, Sendable {
    let itemID: String
    let version: Int
}
