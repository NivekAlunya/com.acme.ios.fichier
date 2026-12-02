//
//  AppNavigationDestination.swift
//  fichier
//
//  Created for Fichier Navigation.
//

import Foundation

/// Typed destinations pushed onto the iOS detail `NavigationStack`.
nonisolated public enum AppNavigationDestination: Hashable, Sendable {
    /// Drills down into a folder or album inside the active storage location.
    case folder(MediaItem)

    /// Underlying `MediaItem` represented by this destination.
    public var folderItem: MediaItem {
        switch self {
        case .folder(let item):
            return item
        }
    }
}
