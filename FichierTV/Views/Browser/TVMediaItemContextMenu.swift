//
//  TVMediaItemContextMenu.swift
//  FichierTV
//

import SwiftUI
import FichierKit

/// Context menu actions presented when long-pressing a media cell on tvOS.
struct TVMediaItemContextMenu: View {
    let item: MediaSourceItem
    let selectedLayout: MediaSourceLayout
    let onToggleLayout: () -> Void
    let onShowSortDialog: () -> Void

    private var isFavorite: Bool {
        FavoritesManager.shared.isFavorite(item)
    }

    private var isWatched: Bool {
        guard item.type == .video else { return false }
        if case .finished = VideoPlaybackStore.shared.status(for: item) {
            return true
        }
        return false
    }

    var body: some View {
        Button {
            FavoritesManager.shared.toggleFavorite(item)
        } label: {
            Label(
                isFavorite
                    ? String(localized: .Strings.galleryActionRemoveFromFavorites)
                    : String(localized: .Strings.galleryActionAddToFavorites),
                systemImage: isFavorite ? "heart.slash" : "heart"
            )
        }

        if item.type == .video {
            Button {
                if isWatched {
                    VideoPlaybackStore.shared.clearPosition(for: item)
                } else {
                    VideoPlaybackStore.shared.markFinished(for: item)
                }
            } label: {
                Label(
                    isWatched
                        ? String(localized: .Strings.galleryActionMarkUnwatched)
                        : String(localized: .Strings.galleryActionMarkWatched),
                    systemImage: isWatched ? "eye.slash" : "checkmark.circle"
                )
            }
        }

        Divider()

        Button {
            onToggleLayout()
        } label: {
            Label(
                selectedLayout == .grid
                    ? String(localized: .Strings.tvMediaViewList)
                    : String(localized: .Strings.tvMediaViewGrid),
                systemImage: selectedLayout == .grid
                    ? "list.bullet"
                    : "square.grid.2x2"
            )
        }

        Button {
            onShowSortDialog()
        } label: {
            Label(
                String(localized: .Strings.galleryMenuSortBy),
                systemImage: "arrow.up.arrow.down"
            )
        }
    }
}
