//
//  AudioRepeatMode.swift
//  fichier
//
//

import Foundation

/// Repeat behavior for the audio player queue.
public enum AudioRepeatMode: String, CaseIterable, Sendable {
    case off
    case all
    case one

    /// Cycles to the next repeat mode (`off` -> `all` -> `one` -> `off`).
    public var nextMode: AudioRepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    /// SF Symbol icon representing this repeat mode.
    public var iconName: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}
