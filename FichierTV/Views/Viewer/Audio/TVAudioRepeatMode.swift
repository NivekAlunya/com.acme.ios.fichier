//
//  TVAudioRepeatMode.swift
//  FichierTV
//

import Foundation

/// Repeat mode options for tvOS audio queue playback.
public enum TVAudioRepeatMode: String, CaseIterable, Sendable {
    case off
    case all
    case one

    /// SF Symbol name representing the repeat mode.
    public var iconName: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    /// Returns the next repeat mode in the cycle (`off -> all -> one -> off`).
    public func next() -> TVAudioRepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}
