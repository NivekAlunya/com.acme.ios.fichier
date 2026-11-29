//
//  FavoriteFilter+Localization.swift
//  fichier
//

import Foundation
import FichierKit

extension FavoriteFilter {
    /// Localized string resource representing the favorite filter in gallery menus.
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
