//
//  TVFavoriteFilter+Localization.swift
//  FichierTV
//

import Foundation
import FichierKit

extension FavoriteFilter {
    /// Localized string resource representing the favorite filter in tvOS browser menus.
    var localizedTitle: LocalizedStringResource {
        switch self {
        case .all:
            return .Strings.galleryFilterAll
        case .favorites:
            return .Strings.galleryFilterFavorites
        case .notFavorites:
            return .Strings.galleryFilterNotFavorites
        }
    }
}
