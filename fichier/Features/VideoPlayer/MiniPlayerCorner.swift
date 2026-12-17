//
//  MiniPlayerCorner.swift
//  fichier
//
//

import SwiftUI

/// Screen corner to which `FloatingMiniPlayerView` snaps when dragged.
enum MiniPlayerCorner: Sendable, Equatable {
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing
}
