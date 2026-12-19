//
//  TVThumbnailView.swift
//  FichierTV
//

import SwiftUI
import FichierKit

/// Asynchronously loads and renders downsampled thumbnails with cooperative cancellation.
public struct TVThumbnailView: View {
    public let item: MediaSourceItem
    public let targetSize: CGSize
    public let siblingItems: [MediaSourceItem]

    @State private var thumbnailImage: UIImage?
    @State private var isLoading = false

    public init(
        item: MediaSourceItem,
        targetSize: CGSize,
        siblingItems: [MediaSourceItem] = []
    ) {
        self.item = item
        self.targetSize = targetSize
        self.siblingItems = siblingItems
    }

    public var body: some View {
        ZStack {
            if let thumbnailImage {
                Image(uiImage: thumbnailImage)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            } else {
                placeholderView
            }
        }
        .clipped()
        .task(id: taskIdentity) {
            await loadThumbnail()
        }
    }

    private var taskIdentity: String {
        if item.type == .folder {
            return "\(item.id)|\(FolderIconRevisionStore.shared.revision)"
        }
        return item.id
    }

    @ViewBuilder
    private var placeholderView: some View {
        ZStack {
            Color.secondary.opacity(0.15)

            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                Image(systemName: iconName)
                    .font(.system(size: min(targetSize.width, targetSize.height) * 0.35))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var iconName: String {
        switch item.type {
        case .folder:
            return "folder.fill"
        case .video:
            return "video.fill"
        case .audio:
            return "music.note"
        case .image:
            return "photo.fill"
        }
    }

    private func loadThumbnail() async {
        if item.type == .folder {
            let icon = await item.linkedFolderIcon()
            if let icon, !Task.isCancelled {
                thumbnailImage = icon
            }
            return
        }

        thumbnailImage = nil

        let isCached = await isPrecached(item: item)
        if isCached {
            if let cachedImage = await fetchThumbnailOnce(), !Task.isCancelled {
                thumbnailImage = cachedImage
                item.linkThumbnailAsFolderIconIfMissing(cachedImage)
                return
            }
        }

        guard !Task.isCancelled else { return }
        isLoading = true
        ThumbnailPrefetchCoordinator.shared.beginVisibleLoad()
        defer {
            isLoading = false
            ThumbnailPrefetchCoordinator.shared.endVisibleLoad()
        }

        let loaded = await fetchThumbnailOnce()

        if let loaded {
            if !Task.isCancelled {
                thumbnailImage = loaded
                // Link folder icon only if freshly generated (no cache hit)
                if !isCached {
                    item.linkThumbnailAsFolderIcon(loaded)
                }
            }
            return
        }

        if item.type == .video && !Task.isCancelled {
            await retryVideoThumbnail()
        }
    }

    private func retryVideoThumbnail() async {
        try? await Task.sleep(for: .milliseconds(1500))
        guard !Task.isCancelled else { return }
        let retried = await fetchThumbnailOnce()
        if let retried, !Task.isCancelled {
            thumbnailImage = retried
            item.linkThumbnailAsFolderIcon(retried)
        }
    }

    private func isPrecached(item: MediaSourceItem) async -> Bool {
        if item.type == .image {
            if let localURL = item.localURL, localURL.isFileURL {
                return await SMBImageLoader.shared.hasCachedLocalThumbnail(url: localURL, targetSize: targetSize)
            } else if let sourceID = item.sourceID, let share = item.smbShare, let path = item.smbPath {
                return await SMBImageLoader.shared.hasCachedThumbnail(
                    sourceID: sourceID,
                    share: share,
                    path: path,
                    fileName: item.name,
                    fileSize: item.size,
                    modifiedDate: item.modifiedDate,
                    targetSize: targetSize
                )
            }
        } else if item.type == .video {
            if let localURL = item.localURL, localURL.isFileURL {
                return await SMBVideoThumbnailLoader.shared.hasCachedLocalThumbnail(url: localURL, targetSize: targetSize)
            } else if let sourceID = item.sourceID, let share = item.smbShare, let path = item.smbPath {
                return await SMBVideoThumbnailLoader.shared.hasCachedThumbnail(
                    sourceID: sourceID,
                    share: share,
                    path: path,
                    fileName: item.name,
                    fileSize: item.size,
                    modifiedDate: item.modifiedDate,
                    targetSize: targetSize
                )
            }
        }
        return false
    }

    private func fetchThumbnailOnce() async -> UIImage? {
        if let phID = item.phAssetIdentifier {
            return await PhotoThumbnailLoader.shared.loadThumbnail(for: phID, targetSize: targetSize)
        } else if item.type == .video {
            if let localURL = item.localURL, localURL.isFileURL {
                return await SMBVideoThumbnailLoader.shared.loadThumbnail(
                    from: localURL,
                    fileName: item.name,
                    targetSize: targetSize,
                    itemID: item.id
                )
            } else if let sourceID = item.sourceID,
                      let share = item.smbShare,
                      let path = item.smbPath {
                return await SMBVideoThumbnailLoader.shared.loadThumbnail(
                    sourceID: sourceID,
                    share: share,
                    path: path,
                    fileName: item.name,
                    fileSize: item.size,
                    modifiedDate: item.modifiedDate,
                    targetSize: targetSize,
                    itemID: item.id
                )
            } else {
                return nil
            }
        } else if item.type == .image {
            if let localURL = item.localURL, localURL.isFileURL {
                return await SMBImageLoader.shared.loadLocalThumbnail(
                    url: localURL,
                    targetSize: targetSize
                )
            } else if let sourceID = item.sourceID,
                      let share = item.smbShare,
                      let path = item.smbPath {
                return await SMBImageLoader.shared.loadThumbnail(
                    sourceID: sourceID,
                    share: share,
                    path: path,
                    fileName: item.name,
                    fileSize: item.size,
                    modifiedDate: item.modifiedDate,
                    targetSize: targetSize
                )
            } else {
                return nil
            }
        } else if item.type == .audio {
            return await TVAudioCoverResolver.shared.resolveCoverImage(
                for: item,
                siblingItems: siblingItems,
                targetSize: targetSize
            )
        } else {
            return nil
        }
    }
}

#Preview {
    TVThumbnailView(
        item: MediaSourceItem(
            id: "123",
            name: "image.jpg",
            path: "image.jpg",
            type: .image,
            localURL: URL(string: "https://www.example.com/image.jpg")
        ),
        targetSize: CGSize(width: 380, height: 260)
    )
}
