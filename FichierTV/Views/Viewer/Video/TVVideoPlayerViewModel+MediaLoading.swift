//
//  TVVideoPlayerViewModel+MediaLoading.swift
//  FichierTV
//

import AVFoundation
import Foundation
import FichierKit

extension TVVideoPlayerViewModel {

    func loadPhotoKitVideo(assetIdentifier: String, itemID: String, preferredKind: PlayerEngineKind) {
        playbackState = .loading
        mediaLoadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let url = try await PhotoVideoLoader.shared.loadVideoURL(for: assetIdentifier)
                guard !Task.isCancelled, self.currentItem.id == itemID else { return }
                self.resolvedMediaURL = url
                self.mount(url: url, kind: preferredKind)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.currentItem.id == itemID else { return }
                self.playbackState = .failed(error.localizedDescription)
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func loadSMBVideo(item: MediaSourceItem, preferredKind: PlayerEngineKind) {
        guard let sourceID = item.sourceID,
              let share = item.smbShare,
              let path = item.smbPath else { return }

        let fileName = item.name
        let totalSize = item.size
        let itemID = item.id

        playbackState = .loading
        mediaLoadTask = Task { [weak self] in
            guard let self, !Task.isCancelled, self.currentItem.id == itemID else { return }

            guard let sharesSource = await self.resolver.resolve(sourceID: sourceID) as? SharesMediaSource else {
                guard !Task.isCancelled, self.currentItem.id == itemID else { return }
                let errorDesc = String(localized: .Strings.videoPlayerErrorResolveServer)
                self.playbackState = .failed(errorDesc)
                self.errorMessage = errorDesc
                return
            }

            guard let resolvedSMBURL = VLCPlaybackOptions.makeSMBURL(
                host: sharesSource.server.host,
                share: share,
                relativePath: path
            ) else {
                guard !Task.isCancelled, self.currentItem.id == itemID else { return }
                let errorDesc = String(localized: .Strings.videoPlayerErrorDirectSmbUrl)
                self.playbackState = .failed(errorDesc)
                self.errorMessage = errorDesc
                return
            }

            self.directSMBURL = resolvedSMBURL
            self.vlcPlaybackOptions = VLCPlaybackOptions.forMedia(
                fileSize: totalSize,
                username: sharesSource.server.username,
                password: sharesSource.password
            )

            guard !Task.isCancelled, self.currentItem.id == itemID else { return }

            if preferredKind == .native && totalSize > 0 {
                self.smbResourceLoaderDelegate?.cancelAll()
                guard let playbackClient = self.resolveDedicatedPlaybackClient(from: sharesSource, itemID: itemID) else {
                    return
                }

                let streamURL = SMBAVAssetResourceLoaderDelegate.makeStreamURL(fileName: fileName)
                let delegate = SMBAVAssetResourceLoaderDelegate(
                    client: playbackClient,
                    share: share,
                    path: path,
                    fileName: fileName,
                    fileSize: totalSize,
                    chunkSize: SMBAVAssetResourceLoaderDelegate.recommendedChunkSize(forFileSize: totalSize)
                )
                self.smbResourceLoaderDelegate = delegate

                let asset = AVURLAsset(url: streamURL)
                asset.resourceLoader.setDelegate(delegate, queue: self.playerResourceLoaderQueue)
                self.thumbnailCoordinator.registerAsset(asset, forAssetKey: itemID)

                let playerItem = AVPlayerItem(asset: asset)
                playerItem.preferredForwardBufferDuration =
                    SMBAVAssetResourceLoaderDelegate.recommendedForwardBufferDuration(forFileSize: totalSize)
                self.resolvedMediaURL = streamURL
                self.mount(url: streamURL, kind: .native, playerItem: playerItem)
            } else {
                self.resolvedMediaURL = resolvedSMBURL
                self.mount(url: resolvedSMBURL, kind: .extended)
            }
        }
    }
}
