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

    var alignment: Alignment {
        switch self {
        case .topLeading: return .topLeading
        case .topTrailing: return .topTrailing
        case .bottomLeading: return .bottomLeading
        case .bottomTrailing: return .bottomTrailing
        }
    }
}
