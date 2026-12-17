//
//  MiniPlayerContainerGeometry.swift
//  fichier
//
//

import SwiftUI

/// Container bounds and safe-area insets used to dock `FloatingMiniPlayerView` clear of system bars.
nonisolated struct MiniPlayerContainerGeometry: Equatable, Sendable {
    var size: CGSize = .zero
    var safeAreaInsets: EdgeInsets = EdgeInsets()
}
