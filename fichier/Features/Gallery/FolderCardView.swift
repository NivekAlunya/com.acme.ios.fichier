//
//  FolderCardView.swift
//  fichier
//

import SwiftUI
import FichierKit

/// Portrait edge-to-edge folder card matching `MediaThumbnailCell` and tvOS `TVMediaGridItemView`.
///
/// Renders a 3:4 portrait thumbnail (linked folder icon, Photos album cover, or `FichierTheme.accent` placeholder) with
/// top/bottom gradient scrims, top title & favorite indicator, bottom-leading `FOLDER` format capsule,
/// and bottom-trailing navigation chevron.
struct FolderCardView: View {
    private static let topScrim = LinearGradient(
        colors: [Color.black.opacity(0.55), Color.clear],
        startPoint: .top,
        endPoint: .bottom
    )

    private static let bottomScrim = LinearGradient(
        colors: [Color.clear, Color.black.opacity(0.60)],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Folder to render.
    let folder: MediaItem

    /// Grid density sizing used for responsive typography, padding, and badge scaling.
    var gridSize: GridSize = .medium

    /// Optional storage manager used to load cover thumbnails for Photos albums.
    var manager: StorageLocationManager?

    /// Linked thumbnail, if one exists.
    @State private var thumbnail: UIImage?

    @Environment(\.fichierTheme) private var theme

    private var isFavorite: Bool {
        FavoritesManager.shared.isFavorite(folder)
    }

    var body: some View {
        thumbnailView
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay(alignment: .top) {
                topStatusOverlay
            }
            .overlay(alignment: .bottom) {
                bottomOverlay
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .task(id: folder.id) {
                await loadThumbnail()
            }
    }

    private func loadThumbnail() async {
        let loaded: UIImage?
        if let manager {
            loaded = await manager.fetchFolderThumbnail(for: folder)
        } else {
            loaded = await MediaCacheManager.shared.folderIcon(
                folderPath: folder.path,
                shareName: folder.shareName,
                connectionID: folder.connectionID
            )
        }
        guard !Task.isCancelled else { return }
        thumbnail = loaded
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if let thumbnail {
            Color.clear
                .overlay {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
        } else {
            ZStack {
                theme.accent.opacity(0.14)
                Image(systemName: folder.folderIconName ?? "folder.fill")
                    .font(.largeTitle)
                    .foregroundStyle(theme.accent.gradient)
            }
        }
    }

    @ViewBuilder
    private var topStatusOverlay: some View {
        HStack(alignment: .top, spacing: 6) {
            Text(folder.name)
                .font(gridSize.titleFont)
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isFavorite {
                Image(systemName: "heart.fill")
                    .font(gridSize.iconFont)
                    .foregroundColor(.red)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.45), in: Capsule())
            }
        }
        .padding(.horizontal, gridSize == .large ? 8 : 6)
        .padding(.top, gridSize == .large ? 8 : 6)
        .padding(.bottom, 16)
        .background(Self.topScrim)
    }

    @ViewBuilder
    private var bottomOverlay: some View {
        let info = MediaItemFormatStyle.formatInfo(for: folder)
        HStack(alignment: .bottom, spacing: 6) {
            HStack(spacing: gridSize == .large ? 3.5 : 2.5) {
                Image(systemName: info.pictogramName)
                    .font(gridSize.iconFont)

                Text(info.label)
                    .font(gridSize.capsuleFont)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundColor(.white)
            .padding(.horizontal, gridSize == .large ? 4.5 : 3.5)
            .padding(.vertical, gridSize == .large ? 2 : 1.5)
            .background(theme.carbon.opacity(0.88), in: RoundedRectangle(cornerRadius: 6))

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(gridSize.detailFont)
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, gridSize == .large ? 8 : 6)
        .padding(.bottom, gridSize == .large ? 8 : 6)
        .padding(.top, 16)
        .background(Self.bottomScrim)
    }
}
