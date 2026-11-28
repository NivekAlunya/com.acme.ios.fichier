//
//  TVBrowserFocusTarget.swift
//  FichierTV
//
//

import Foundation

/// Focus targets for remote navigation within `TVMediaBrowserView`.
public enum TVBrowserFocusTarget: Hashable, Sendable {
    case item(String)
    case optionsMenu
    case searchField
    case clearSearch
    case sort
    case grid
    case list
}
