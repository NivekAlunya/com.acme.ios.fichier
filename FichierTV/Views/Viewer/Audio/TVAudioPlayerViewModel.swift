//
//  TVAudioPlayerViewModel.swift
//  FichierTV
//

import AVFoundation
import Foundation
import Observation
import UIKit
import FichierKit

/// `@Observable` `@MainActor` view model driving tvOS audio queue playback across
/// `AVPlayerEngine` (native formats) and `TVVLCPlayerEngine` (extended formats).
@Observable
@MainActor
public final class TVAudioPlayerViewModel {
    public private(set) var tracks: [MediaSourceItem]
    public private(set) var currentIndex: Int

    public private(set) var playbackState: PlayerPlaybackState = .idle
    public private(set) var isPlaying: Bool = false
    public var currentTime: Double = 0
    public private(set) var duration: Double = 0
    public private(set) var activeEngineKind: PlayerEngineKind = .native
    public private(set) var errorMessage: String?

    public var repeatMode: TVAudioRepeatMode = .off
    public private(set) var isShuffled: Bool = false
    public var isShowingQueueSheet: Bool = false
    public private(set) var isCurrentItemFavorite: Bool = false
    public private(set) var coverImage: UIImage?

    public let nativeEngine: AVPlayerEngine
    public let extendedEngine: TVVLCPlayerEngine
    private var activeEngine: any PlayerEngine

    private let originalTracks: [MediaSourceItem]
    private let siblingItems: [MediaSourceItem]
    private let resolver: any MediaSourceResolverProtocol
    private let remoteCommandBridge: any TVRemoteCommandHandling
    private let favoritesManager: any FavoritesManagerProtocol
    private let playerResourceLoaderQueue = FichierResourceLoaderQueue.makePlayerQueue()

    private var mediaLoadTask: Task<Void, Never>?
    private var coverTask: Task<Void, Never>?
    private var smbResourceLoaderDelegate: SMBAVAssetResourceLoaderDelegate?
    private var dedicatedPlaybackClient: (any SMBClientProtocol)?
    private var ownsDedicatedPlaybackClient = false
    private var resolvedMediaURL: URL?
    private var directSMBURL: URL?
    private var vlcPlaybackOptions: VLCPlaybackOptions?
    private var hasAttemptedFallback: Bool = false
    private var isRemoteCommandBridgeActive: Bool = false
    private var lastPublishedNowPlayingTime: Double = -10

    public var currentItem: MediaSourceItem {
        guard !tracks.isEmpty, currentIndex >= 0, currentIndex < tracks.count else {
            return MediaSourceItem(id: "empty", name: "", path: "", type: .audio)
        }
        return tracks[currentIndex]
    }

    /// Track title with file extension stripped for clean Now Playing display.
    public var displayTitle: String {
        let name = currentItem.name
        let base = (name as NSString).deletingPathExtension
        return base.isEmpty ? name : base
    }

    /// Parent folder or share name used as secondary subtitle.
    public var folderDisplayName: String? {
        let path = currentItem.smbPath ?? currentItem.path
        let parent = (path as NSString).deletingLastPathComponent
        let last = (parent as NSString).lastPathComponent
        if !last.isEmpty && last != "/" && last != "." {
            return last
        }
        return currentItem.smbShare
    }

    public var hasMultipleTracks: Bool {
        tracks.count > 1
    }

    public var canGoPrevious: Bool {
        if currentTime > 3.0 { return true }
        if repeatMode == .all && tracks.count > 1 { return true }
        return currentIndex > 0
    }

    public var canGoNext: Bool {
        if (repeatMode == .all || repeatMode == .one) && !tracks.isEmpty { return true }
        return currentIndex < tracks.count - 1
    }

    public init(
        initialItem: MediaSourceItem,
        tracks: [MediaSourceItem],
        resolver: any MediaSourceResolverProtocol = DefaultMediaSourceResolver.shared,
        remoteCommandBridge: any TVRemoteCommandHandling = TVSystemRemoteCommandBridge(),
        favoritesManager: any FavoritesManagerProtocol = FavoritesManager.shared
    ) {
        let audioTracks = tracks.filter { $0.type == .audio }
        let resolved = audioTracks.isEmpty ? [initialItem] : audioTracks
        self.originalTracks = resolved
        self.siblingItems = tracks
        self.tracks = resolved
        self.currentIndex = resolved.firstIndex(where: { $0.id == initialItem.id }) ?? 0

        let native = AVPlayerEngine()
        let extended = TVVLCPlayerEngine()
        self.nativeEngine = native
        self.extendedEngine = extended
        self.activeEngine = native
        self.resolver = resolver
        self.remoteCommandBridge = remoteCommandBridge
        self.favoritesManager = favoritesManager
        self.isCurrentItemFavorite = favoritesManager.isFavorite(id: initialItem.id)

        setupEngineCallbacks()
    }

    // MARK: - Playback Lifecycle

    public func loadCurrentTrack(preferredEngine: PlayerEngineKind? = nil) {
        MediaDetailStore.shared.setPlaybackActive(true)
        Task { await SMBVideoThumbnailLoader.shared.setPlaybackActive(true) }

        errorMessage = nil
        hasAttemptedFallback = false
        resolvedMediaURL = nil
        directSMBURL = nil
        vlcPlaybackOptions = nil
        lastPublishedNowPlayingTime = -10
        currentTime = 0
        duration = 0
        isCurrentItemFavorite = favoritesManager.isFavorite(id: currentItem.id)
        activateRemoteCommandBridgeIfNeeded()

        mediaLoadTask?.cancel()
        mediaLoadTask = nil
        smbResourceLoaderDelegate?.cancelAll()
        smbResourceLoaderDelegate = nil
        releaseDedicatedPlaybackClient()
        activeEngine.tearDown()

        let item = currentItem
        let kind = preferredEngine ?? preferredEngineKind(for: item)
        setActiveEngine(kind: kind)
        loadCoverImage(for: item)

        if let localURL = item.localURL {
            resolvedMediaURL = localURL
            vlcPlaybackOptions = VLCPlaybackOptions.forMedia(fileSize: item.size)
            mount(url: localURL, kind: kind)
        } else if item.sourceID != nil, item.smbShare != nil, item.smbPath != nil {
            loadSMBAudio(item: item, preferredKind: kind)
        } else {
            let desc = String(localized: .Strings.videoPlayerErrorLocateSource(item.name))
            playbackState = .failed(desc)
            errorMessage = desc
        }
    }

    public func preferredEngineKind(for item: MediaSourceItem) -> PlayerEngineKind {
        let ext = (item.name as NSString).pathExtension
        return SupportedMediaTypes.isExtendedAudio(extension: ext) ? .extended : .native
    }

    public func togglePlayPause() {
        if playbackState == .paused && duration > 0 && currentTime >= max(0, duration - 0.5) {
            activeEngine.seek(to: 0, precision: .exact)
        }
        if isPlaying {
            activeEngine.pause()
        } else {
            activeEngine.play()
        }
    }

    public func seekRelative(_ deltaSeconds: Double) {
        let upperBound = duration > 0 ? duration : Double.greatestFiniteMagnitude
        let target = min(max(0, currentTime + deltaSeconds), upperBound)
        seek(to: target)
    }

    public func seek(to seconds: Double) {
        let upperBound = duration > 0 ? duration : seconds
        let clamped = min(max(0, seconds), upperBound)
        currentTime = clamped
        activeEngine.seek(to: clamped, precision: .automatic)
        publishNowPlaying(force: true)
    }

    public func next(fromCompletion: Bool = false) {
        guard !tracks.isEmpty else { return }
        if fromCompletion && repeatMode == .one {
            currentTime = 0
            activeEngine.seek(to: 0, precision: .exact)
            activeEngine.play()
            return
        }
        if currentIndex < tracks.count - 1 {
            currentIndex += 1
            loadCurrentTrack()
        } else if repeatMode == .all {
            currentIndex = 0
            loadCurrentTrack()
        } else if fromCompletion {
            activeEngine.pause()
            playbackState = .paused
            isPlaying = false
            currentTime = 0
        }
    }

    public func previous() {
        guard !tracks.isEmpty else { return }
        if currentTime > 3.0 {
            currentTime = 0
            activeEngine.seek(to: 0, precision: .exact)
            publishNowPlaying(force: true)
            return
        }
        if currentIndex > 0 {
            currentIndex -= 1
            loadCurrentTrack()
        } else if repeatMode == .all && tracks.count > 1 {
            currentIndex = tracks.count - 1
            loadCurrentTrack()
        }
    }

    public func selectTrack(at index: Int) {
        guard index >= 0, index < tracks.count else { return }
        currentIndex = index
        isShowingQueueSheet = false
        loadCurrentTrack()
    }

    public func cycleRepeatMode() {
        repeatMode = repeatMode.next()
    }

    public func toggleShuffle() {
        let current = currentItem
        isShuffled.toggle()
        if isShuffled {
            var remaining = originalTracks.filter { $0.id != current.id }
            remaining.shuffle()
            tracks = [current] + remaining
            currentIndex = 0
        } else {
            tracks = originalTracks
            currentIndex = originalTracks.firstIndex(where: { $0.id == current.id }) ?? 0
        }
    }

    public func switchEngine() {
        let nextKind: PlayerEngineKind = (activeEngineKind == .native) ? .extended : .native
        loadCurrentTrack(preferredEngine: nextKind)
    }

    public func toggleFavorite() {
        favoritesManager.toggleFavorite(id: currentItem.id)
        isCurrentItemFavorite = favoritesManager.isFavorite(id: currentItem.id)
    }

    public func tearDown() {
        mediaLoadTask?.cancel()
        mediaLoadTask = nil
        coverTask?.cancel()
        coverTask = nil
        smbResourceLoaderDelegate?.cancelAll()
        smbResourceLoaderDelegate = nil
        releaseDedicatedPlaybackClient()
        nativeEngine.tearDown()
        extendedEngine.tearDown()
        if isRemoteCommandBridgeActive {
            remoteCommandBridge.deactivate()
            isRemoteCommandBridgeActive = false
        }
        MediaDetailStore.shared.setPlaybackActive(false)
        Task { await SMBVideoThumbnailLoader.shared.setPlaybackActive(false) }
    }

    private func acquirePlaybackClient(from sharesSource: SharesMediaSource) -> (client: any SMBClientProtocol, createdDedicated: Bool) {
        if let existing = dedicatedPlaybackClient {
            return (existing, false)
        }
        let candidate = sharesSource.makePlaybackClient()
        let isDedicated = (candidate as AnyObject) !== (sharesSource.client as AnyObject)
        dedicatedPlaybackClient = candidate
        ownsDedicatedPlaybackClient = isDedicated
        return (candidate, isDedicated)
    }

    private func releaseDedicatedPlaybackClient() {
        guard let client = dedicatedPlaybackClient else {
            ownsDedicatedPlaybackClient = false
            return
        }
        let shouldDisconnect = ownsDedicatedPlaybackClient
        dedicatedPlaybackClient = nil
        ownsDedicatedPlaybackClient = false
        guard shouldDisconnect else { return }
        Task {
            await client.disconnect()
        }
    }

    // MARK: - Private Loading & Engine Wiring

    private func loadCoverImage(for item: MediaSourceItem) {
        coverTask?.cancel()
        coverImage = nil
        let targetID = item.id
        coverTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let resolved = await TVAudioCoverResolver.shared.resolveCoverImage(
                for: item,
                siblingItems: self.siblingItems,
                targetSize: CGSize(width: 1024, height: 1024),
                resolver: self.resolver
            )
            guard !Task.isCancelled, self.currentItem.id == targetID else { return }
            self.coverImage = resolved
            self.publishNowPlaying(force: true)
        }
    }

    private func loadSMBAudio(item: MediaSourceItem, preferredKind: PlayerEngineKind) {
        guard let sourceID = item.sourceID,
              let share = item.smbShare,
              let path = item.smbPath else {
            return
        }

        let itemID = item.id
        playbackState = .loading
        mediaLoadTask = Task { [weak self] in
            guard let self, !Task.isCancelled, self.currentItem.id == itemID else { return }
            guard let sharesSource = await self.resolver.resolve(sourceID: sourceID) as? SharesMediaSource else {
                guard !Task.isCancelled, self.currentItem.id == itemID else { return }
                let msg = String(localized: .Strings.videoPlayerErrorResolveServer)
                self.playbackState = .failed(msg)
                self.errorMessage = msg
                return
            }

            guard let resolvedSMBURL = VLCPlaybackOptions.makeSMBURL(
                host: sharesSource.server.host,
                share: share,
                relativePath: path
            ) else {
                guard !Task.isCancelled, self.currentItem.id == itemID else { return }
                let msg = String(localized: .Strings.videoPlayerErrorDirectSmbUrl)
                self.playbackState = .failed(msg)
                self.errorMessage = msg
                return
            }

            let (streamClient, createdDedicated) = self.acquirePlaybackClient(from: sharesSource)

            let resolvedSize: Int64
            if item.size > 0 {
                resolvedSize = item.size
            } else {
                resolvedSize = (try? await streamClient.fileSize(share: share, path: path)) ?? 0
            }
            guard !Task.isCancelled, self.currentItem.id == itemID else {
                if createdDedicated,
                   (self.dedicatedPlaybackClient as AnyObject?) === (streamClient as AnyObject) {
                    self.releaseDedicatedPlaybackClient()
                }
                return
            }

            self.directSMBURL = resolvedSMBURL
            self.vlcPlaybackOptions = VLCPlaybackOptions.forMedia(
                fileSize: resolvedSize,
                username: sharesSource.server.username,
                password: sharesSource.password
            )

            if preferredKind == .native && resolvedSize > 0 {
                self.smbResourceLoaderDelegate?.cancelAll()
                let streamURL = SMBAVAssetResourceLoaderDelegate.makeStreamURL(fileName: item.name)
                let delegate = SMBAVAssetResourceLoaderDelegate(
                    client: streamClient,
                    share: share,
                    path: path,
                    fileName: item.name,
                    fileSize: resolvedSize,
                    chunkSize: SMBAVAssetResourceLoaderDelegate.recommendedChunkSize(forFileSize: resolvedSize)
                )
                self.smbResourceLoaderDelegate = delegate

                let asset = AVURLAsset(url: streamURL)
                asset.resourceLoader.setDelegate(delegate, queue: self.playerResourceLoaderQueue)

                let playerItem = AVPlayerItem(asset: asset)
                playerItem.preferredForwardBufferDuration =
                    SMBAVAssetResourceLoaderDelegate.recommendedForwardBufferDuration(forFileSize: resolvedSize)
                self.resolvedMediaURL = streamURL
                self.mount(url: streamURL, kind: .native, playerItem: playerItem)
            } else {
                self.resolvedMediaURL = resolvedSMBURL
                self.mount(url: resolvedSMBURL, kind: .extended)
            }
        }
    }

    private func mount(url: URL, kind: PlayerEngineKind, playerItem: AVPlayerItem? = nil) {
        if kind == .extended {
            nativeEngine.pause()
        } else {
            extendedEngine.pause()
        }
        setActiveEngine(kind: kind)

        switch kind {
        case .native:
            if let playerItem {
                nativeEngine.load(playerItem: playerItem)
            } else {
                nativeEngine.load(url: url)
            }
            nativeEngine.play()
        case .extended:
            extendedEngine.load(url: url, startPosition: 0, options: vlcPlaybackOptions)
            extendedEngine.play()
        }
    }

    private func setActiveEngine(kind: PlayerEngineKind) {
        activeEngineKind = kind
        activeEngine = (kind == .native) ? nativeEngine : extendedEngine
    }

    private func setupEngineCallbacks() {
        nativeEngine.onError = { [weak self] error in
            guard let self, self.activeEngineKind == .native else { return }
            self.attemptEngineFallback(from: .native, failedError: error)
        }
        nativeEngine.onPlaybackEnded = { [weak self] in
            guard let self, self.activeEngineKind == .native else { return }
            self.next(fromCompletion: true)
        }
        nativeEngine.onStateUpdate = { [weak self] state in
            guard let self, self.activeEngineKind == .native else { return }
            self.playbackState = state
            self.isPlaying = self.nativeEngine.isPlaying
            self.publishNowPlaying(force: true)
        }
        nativeEngine.onTimeUpdate = { [weak self] time in
            guard let self, self.activeEngineKind == .native else { return }
            self.currentTime = time
            self.publishNowPlaying(force: false)
        }
        nativeEngine.onDurationUpdate = { [weak self] dur in
            guard let self, self.activeEngineKind == .native else { return }
            self.duration = dur
            self.publishNowPlaying(force: true)
        }

        extendedEngine.onError = { [weak self] error in
            guard let self, self.activeEngineKind == .extended else { return }
            self.attemptEngineFallback(from: .extended, failedError: error)
        }
        extendedEngine.onPlaybackEnded = { [weak self] in
            guard let self, self.activeEngineKind == .extended else { return }
            self.next(fromCompletion: true)
        }
        extendedEngine.onStateUpdate = { [weak self] state in
            guard let self, self.activeEngineKind == .extended else { return }
            self.playbackState = state
            self.isPlaying = self.extendedEngine.isPlaying
            self.publishNowPlaying(force: true)
        }
        extendedEngine.onTimeUpdate = { [weak self] time in
            guard let self, self.activeEngineKind == .extended else { return }
            self.currentTime = time
            self.publishNowPlaying(force: false)
        }
        extendedEngine.onDurationUpdate = { [weak self] dur in
            guard let self, self.activeEngineKind == .extended else { return }
            self.duration = dur
            self.publishNowPlaying(force: true)
        }
    }

    private func attemptEngineFallback(from failedKind: PlayerEngineKind, failedError: Error) {
        guard !hasAttemptedFallback, let url = resolvedMediaURL else {
            playbackState = .failed(failedError.localizedDescription)
            errorMessage = failedError.localizedDescription
            return
        }
        hasAttemptedFallback = true
        let fallbackKind: PlayerEngineKind = (failedKind == .native) ? .extended : .native
        activeEngine.tearDown()
        if fallbackKind == .extended,
           currentItem.sourceID != nil, currentItem.smbShare != nil, currentItem.smbPath != nil {
            smbResourceLoaderDelegate?.cancelAll()
            loadSMBAudio(item: currentItem, preferredKind: .extended)
            return
        }
        if fallbackKind == .native,
           directSMBURL != nil || (currentItem.sourceID != nil && currentItem.smbShare != nil && currentItem.smbPath != nil) {
            loadSMBAudio(item: currentItem, preferredKind: .native)
            return
        }
        mount(url: url, kind: fallbackKind)
    }

    private func activateRemoteCommandBridgeIfNeeded() {
        guard !isRemoteCommandBridgeActive else { return }
        isRemoteCommandBridgeActive = true
        remoteCommandBridge.activate(callbacks: TVRemoteCommandCallbacks(
            onSeekBegan: { [weak self] isForward, _ in
                self?.seekRelative(isForward ? 15 : -15)
            },
            onSeekEnded: { _, _ in },
            onTapSkip: { [weak self] isForward, _ in
                self?.seekRelative(isForward ? 15 : -15)
            },
            onPlay: { [weak self] in
                guard let self, !self.isPlaying else { return }
                self.togglePlayPause()
            },
            onPause: { [weak self] in
                guard let self, self.isPlaying else { return }
                self.togglePlayPause()
            },
            onTogglePlayPause: { [weak self] _ in
                self?.togglePlayPause()
            }
        ))
    }

    private func publishNowPlaying(force: Bool) {
        guard isRemoteCommandBridgeActive else { return }
        if !force && abs(currentTime - lastPublishedNowPlayingTime) < 1.0 {
            return
        }
        lastPublishedNowPlayingTime = currentTime
        remoteCommandBridge.updateNowPlaying(
            title: displayTitle,
            currentTime: currentTime,
            duration: duration,
            isPlaying: isPlaying,
            artworkImage: coverImage
        )
    }
}
