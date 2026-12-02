//
//  AppNavigationSheet.swift
//  fichier
//
//  Created for Fichier Navigation.
//

import Foundation

/// Modal sheets presented from the root split view.
nonisolated public enum AppNavigationSheet: String, Identifiable, Hashable, Sendable {
    case settings
    case addRemote

    public var id: String {
        rawValue
    }
}
