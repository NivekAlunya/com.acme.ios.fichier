//
//  VideoPlayerController+StreamLoading.swift
//  fichier
//

import AVFoundation
import FichierKit
import Wappn

extension VideoPlayerController {

    func linkFolderVideoThumbnail(for item: MediaItem) {
        folderIconTask?.cancel()
        folderIconTask = Task(priority: .utility) { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled else { return }
            if let thumb = await self.manager.downloadThumbnail(for: item) {
                guard !Task.isCancelled else { return }
                MediaCacheManager.shared.linkFolderIcon(
                    thumb,
                    childPath: item.path,
                    shareName: item.shareName,
                    connectionID: item.connectionID,
                    isVideo: true
                )
            }
        }
    }

    func loadRemoteOrPhotosStream(for item: MediaItem, isExtended: Bool) async {
        if item.phAssetIdentifier != nil {
            do {
                let videoURL = try await manager.fetchVideoURL(for: item)
                guard !Task.isCancelled else { return }
                self.shareableVideoURL = videoURL
                if isExtended {
                    self.setupExtendedEngine(with: videoURL, for: item)
                } else {
                    self.setupNativeEngine(with: AVPlayerItem(url: videoURL), for: item, isRemoteStream: false)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.presentPlaybackError(error.localizedDescription)
            }
            return
        }

        #if DEBUG
        let resolveStart = ContinuousClock.now
        #endif
        let validItem = await manager.resolveValidItem(for: item)
        #if DEBUG
        let resolveDur = resolveStart.duration(to: .now)
        let resolveMs = Int(resolveDur.components.seconds * 1000 + resolveDur.components.attoseconds / 1_000_000_000_000_000)
        logi("[Player] resolveValidItem took=\(resolveMs)ms size=\(validItem.size) isExtended=\(isExtended)")
        #endif
        guard !Task.isCancelled else { return }

        if isExtended {
            await setupRemoteExtendedStream(for: validItem)
            return
        }

        await setupRemoteNativeStream(for: validItem)
    }

    func setupRemoteExtendedStream(for validItem: MediaItem) async {
        guard await self.manager.clientActor.activeClient() != nil else {
            let desc = String(localized: .Strings.videoPlayerErrorInvalidStreamUrl)
            self.errorMessage = desc
            self.playbackState = .failed(desc)
            return
        }

        self.engineKind = .extended
        self.player = nil
        self.playbackState = .buffering

        if let server = await self.manager.clientActor.activeServerConnection(),
           let smbURL = VLCPlaybackOptions.makeSMBURL(
               host: server.host,
               share: validItem.shareName,
               relativePath: validItem.smbRelativePath
           ) {
            let password = await self.manager.password(for: server)
            guard !Task.isCancelled else { return }
            let options = VLCPlaybackOptions.forMedia(
                fileSize: validItem.size,
                username: server.username,
                password: password
            )
            self.setupExtendedEngine(with: smbURL, for: validItem, options: options)
            return
        }

        guard !Task.isCancelled else { return }
        self.presentPlaybackError(String(localized: .Strings.videoPlayerErrorExtendedFormat))
    }

    func setupRemoteNativeStream(for validItem: MediaItem) async {
        self.engineKind = .native
        let streamURL = SMBAVAssetResourceLoaderDelegate.makeStreamURL(fileName: validItem.name)
        let client = await resolvePlaybackSMBClient()
        guard validItem.size > 0,
              streamURL.scheme == SMBAVAssetResourceLoaderDelegate.scheme,
              let client else {
            let desc = String(localized: .Strings.videoPlayerErrorInvalidStreamUrl)
            self.errorMessage = desc
            self.playbackState = .failed(desc)
            return
        }

        let asset = AVURLAsset(url: streamURL)
        self.currentAsset = asset
        let delegate = SMBAVAssetResourceLoaderDelegate(
            client: client,
            share: validItem.shareName,
            path: validItem.smbRelativePath,
            fileName: validItem.name,
            fileSize: validItem.size,
            chunkSize: SMBAVAssetResourceLoaderDelegate.recommendedChunkSize(forFileSize: validItem.size)
        )
        self.loaderDelegate = delegate

        // AVAssetResourceLoader requires a GCD queue for delegate callbacks (no async API
        // exists). The delegate is retained in `loaderDelegate` because the asset only holds it weakly.
        asset.resourceLoader.setDelegate(delegate, queue: playerResourceLoaderQueue)

        let playerItem = AVPlayerItem(asset: asset)
        playerItem.preferredForwardBufferDuration =
            SMBAVAssetResourceLoaderDelegate.recommendedForwardBufferDuration(forFileSize: validItem.size)
        self.setupNativeEngine(with: playerItem, for: validItem, isRemoteStream: true)
    }

    /// Returns a dedicated `AMSMB2Client` for native `AVPlayer` streaming so playback never contends
    /// with gallery thumbnails on the shared browser SMB connection.
    func resolvePlaybackSMBClient() async -> (any SMBClientProtocol)? {
        if let activeServer = await manager.clientActor.activeServerConnection() {
            if let existing = playbackSMBClient, await existing.server.id == activeServer.id {
                return existing
            }
            releasePlaybackSMBClient()
            let serverPassword = await manager.password(for: activeServer)
            guard !Task.isCancelled else { return nil }
            let dedicated = AMSMB2Client(server: activeServer, password: serverPassword, label: "playback")
            playbackSMBClient = dedicated
            return dedicated
        }
        releasePlaybackSMBClient()
        return await manager.clientActor.activeClient()
    }

    /// Clears and disconnects the dedicated playback SMB client so TCP sockets are released promptly.
    func releasePlaybackSMBClient() {
        guard let client = playbackSMBClient else { return }
        playbackSMBClient = nil
        Task {
            await client.disconnect()
        }
    }
}
