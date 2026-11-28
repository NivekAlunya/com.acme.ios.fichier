//
//  TVVideoWatchFilter+Localization.swift
//  FichierTV
//

import Foundation
import FichierKit

extension VideoWatchFilter {
    /// Localized string resource representing the watch status filter in tvOS browser menus.
    var localizedTitle: LocalizedStringResource {
        switch self {
        case .all:
            return .Strings.galleryFilterAll
        case .watched:
            return .Strings.galleryFilterWatched
        case .unwatched:
            return .Strings.galleryFilterUnwatched
        }
    }
}
