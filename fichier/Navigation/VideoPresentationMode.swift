//
//  VideoPresentationMode.swift
//  fichier
//
//

import Foundation

/// Presentation state of the app-wide video player session.
public enum VideoPresentationMode: Sendable, Equatable {
    case hidden
    case fullScreen
    case mini
}
