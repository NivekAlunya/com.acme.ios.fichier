//
//  TVMediaListRowView.swift
//  FichierTV
//

import SwiftUI
import FichierKit

/// A list row for Shares presenting full-row highlight and metadata within a 100-120 pt height.
public struct TVMediaListRowView: View {
    @Environment(\.fichierTheme) private var theme
    public let item: MediaSourceItem
    public let siblingItems: [MediaSourceItem]

    @State private var mediaDetail: String?

    private var displayedDetail: String? {
        _ = MediaDetailStore.shared.revision
        return MediaDetailStore.shared.cachedDetail(for: item.id) ?? mediaDetail
    }

    private var isFavorite: Bool {
        FavoritesManager.shared.isFavorite(item)
    }

    private var isVideoFinished: Bool {
        item.type == .video && VideoPlaybackStore.shared.isFinished(for: item)
    }

    public init(item: MediaSourceItem, siblingItems: [MediaSourceItem] = []) {
        self.item = item
        self.siblingItems = siblingItems
    }

    public var body: some View {
        HStack(spacing: 24) {
            leadingPreview
                .frame(width: 120, height: 80)
                .background(Color.secondary.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 6) {
                Text(item.name)
                    .font(.headline)
                    .lineLimit(2)
                    .truncationMode(.middle)

                HStack(spacing: 16) {
                    if item.type != .folder && item.size > 0 {
                        Text(MediaFormatHelper.formatByteCount(item.size))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if let detail = displayedDetail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            HStack(spacing: 12) {
                if isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.title3)
                        .foregroundStyle(.red)
                }

                if isVideoFinished {
                    Image(systemName: "checkmark")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(theme.secondaryAccent)
                }

                trailingAccessory
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(height: 110)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
        .task(id: item.id) {
            guard item.type != .folder, displayedDetail == nil else { return }
            mediaDetail = await MediaDetailStore.shared.resolveDetail(for: item)
        }
    }

    @ViewBuilder
    private var leadingPreview: some View {
        TVThumbnailView(item: item, targetSize: CGSize(width: 120, height: 80), siblingItems: siblingItems)
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        if item.type == .folder {
            Image(systemName: "chevron.right")
                .font(.headline)
                .foregroundStyle(.secondary)
        } else if item.type == .video {
            Image(systemName: "play.circle.fill")
                .font(.title3)
                .foregroundStyle(.tint)
        }
    }

    private var accessibilityDescription: String {
        switch item.type {
        case .folder:
            return "Folder: \(item.name)"
        case .video:
            return "Video: \(item.name), size \(MediaFormatHelper.formatByteCount(item.size))"
        case .audio:
            return "Audio: \(item.name), size \(MediaFormatHelper.formatByteCount(item.size))"
        case .image:
            return "Image: \(item.name), size \(MediaFormatHelper.formatByteCount(item.size))"
        }
    }
}
