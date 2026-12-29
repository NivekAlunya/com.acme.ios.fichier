//
//  AudioPlayerController.swift
//  fichier
//
//

import AVFoundation
import Foundation
import Observation
import SwiftUI
import UIKit
import Wappn
import FichierKit

/// Master `@Observable` `@MainActor` controller driving native (`AVPlayerEngine`) and extended (`TVVLCPlayerEngine`)
/// audio playback, queue management, folder cover-art resolution, and system Now Playing controls.
@Observable
@MainActor
public final class AudioPlayerController {
    public let manager: StorageLocationManager
    public let tracks: [MediaItem]
    public let siblingItems: [MediaItem]

    public var currentItem: MediaItem
    public private(set) var currentlyLoadedItem: MediaItem?
    public private(set) var engineKind: PlayerEngineKind = .native
    public private(set) var engine: (any PlayerEngine)?
    public private(set) var nativeEngine: AVPlayerEngine?
    public private(set) var extendedEngine: TVVLCPlayerEngine?

    public var playbackState: PlayerPlaybackState = .idle
    public var errorMessage: String?
    public var currentPlaybackSeconds: Double = 0
    public var totalDurationSeconds: Double = 0
    public var volume: Double = 1.0
    public var isMuted: Bool = false
    public var playbackRate: Float = 1.0

    public var isShuffled: Bool = false
    public var repeatMode: AudioRepeatMode = .off

    public private(set) var coverImage: UIImage?
    public private(set) var isLoadingCover: Bool = false

    private var currentAsset: AVURLAsset?
    private var loaderDelegate: SMBAVAssetResourceLoaderDelegate?
    private var playbackSMBClient: AMSMB2Client?
    private let playerResourceLoaderQueue = FichierResourceLoaderQueue.makePlayerQueue()

    private var loadTask: Task<Void, Never>?
    private var coverTask: Task<Void, Never>?
    private var hasAttemptedFallback: Bool = false
    private var isExplicitEngineOverride: Bool = false
    var shuffleOrder: [Int] = []

    private let nowPlaying = AudioNowPlayingCoordinator()
    private var lastNowPlayingSyncTime: Double = -10

    public init(
        manager: StorageLocationManager,
        tracks: [MediaItem],
        initialItem: MediaItem,
        siblingItems: [MediaItem] = []
    ) {
        self.manager = manager
        self.tracks = tracks.isEmpty ? [initialItem] : tracks
        self.siblingItems = siblingItems
        self.currentItem = initialItem
        rebuildShuffleOrder()
        configureNowPlayingCallbacks()
    }

    public var displayTitle: String {
        (currentItem.name as NSString).deletingPathExtension
    }

    public var folderDisplayName: String {
        let parent = (currentItem.path as NSString).deletingLastPathComponent
        let last = (parent as NSString).lastPathComponent
        if !last.isEmpty && last != "." && last != "/" {
            return last
        }
        return currentItem.rootName
    }

    // MARK: - Playback Lifecycle

    public func setupPlayer(for item: MediaItem, preferredEngine preferredKind: PlayerEngineKind? = nil) {
        currentItem = item
        currentPlaybackSeconds = 0
        totalDurationSeconds = 0
        lastNowPlayingSyncTime = -10
        tearDownEngineOnly()

        hasAttemptedFallback = false
        isExplicitEngineOverride = (preferredKind != nil)
        currentlyLoadedItem = item
        playbackState = .loading
        errorMessage = nil

        VideoAudioSessionCoordinator.enqueueAudioPlaybackSessionActivation()
        nowPlaying.configureRemoteCommands()
        loadCoverImage(for: item)

        let ext = (item.name as NSString).pathExtension
        let effectiveKind = preferredKind ?? VideoPlaybackStore.shared.preferredEngine(for: item)
        let isExtended = effectiveKind.map { $0 == .extended } ?? SupportedMediaTypes.isExtendedAudio(extension: ext)

        if let localURL = resolvedLocalURL(for: item) {
            if isExtended {
                setupExtendedEngine(with: localURL, for: item)
            } else {
                setupNativeEngine(with: AVPlayerItem(url: localURL), for: item, isRemoteStream: false)
            }
            return
        }

        loadTask = Task { @MainActor [weak self] in
            await self?.loadRemoteStream(for: item, isExtended: isExtended)
        }
    }

    public func playTrack(_ item: MediaItem) {
        setupPlayer(for: item)
    }

    public func play() {
        engine?.play()
        syncNowPlaying()
    }

    public func pause() {
        engine?.pause()
        syncNowPlaying()
    }

    public func togglePlayPause() {
        if playbackState.isPlaying {
            pause()
        } else {
            play()
        }
    }

    public func seek(to seconds: Double) {
        let clamped = totalDurationSeconds > 0
            ? min(max(0, seconds), totalDurationSeconds)
            : max(0, seconds)
        currentPlaybackSeconds = clamped
        engine?.seek(to: clamped, precision: .exact)
        syncNowPlaying()
    }

    public func jump(by deltaSeconds: Double) {
        seek(to: currentPlaybackSeconds + deltaSeconds)
    }

    public func setVolume(_ value: Double) {
        let clamped = min(max(0, value), 1)
        volume = clamped
        engine?.volume = clamped
    }

    public func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        engine?.playbackRate = rate
        syncNowPlaying()
    }

    public func switchEngine() {
        let targetItem = currentlyLoadedItem ?? currentItem
        let nextKind: PlayerEngineKind = (engineKind == .native) ? .extended : .native
        VideoPlaybackStore.shared.setPreferredEngine(nextKind, for: targetItem)
        setupPlayer(for: targetItem, preferredEngine: nextKind)
    }

    public func tearDownPlayer(deactivateAudioSession: Bool) {
        coverTask?.cancel()
        coverTask = nil
        tearDownEngineOnly()
        releasePlaybackSMBClient()
        nowPlaying.tearDown()
        if deactivateAudioSession {
            VideoAudioSessionCoordinator.enqueueSessionDeactivation()
        }
    }

    // MARK: - Cover Image Lookup

    private func loadCoverImage(for item: MediaItem) {
        coverTask?.cancel()
        isLoadingCover = true
        coverTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let resolved = await FolderCoverImageResolver.shared.resolveCoverImage(
                for: item,
                in: self.manager,
                siblingItems: self.siblingItems,
                maxDimension: 1024
            )
            guard !Task.isCancelled, self.currentItem.id == item.id else { return }
            self.coverImage = resolved
            self.isLoadingCover = false
            self.syncNowPlaying()
        }
    }

    // MARK: - Engine Setup

    private func resolvedLocalURL(for item: MediaItem) -> URL? {
        if let local = item.localURL, FileManager.default.fileExists(atPath: local.path) {
            return local
        }
        let cached = MediaCacheManager.shared.localDocumentURL(for: item)
        if FileManager.default.fileExists(atPath: cached.path) {
            return cached
        }
        return nil
    }

    private func loadRemoteStream(for item: MediaItem, isExtended: Bool) async {
        let validItem = await manager.resolveValidItem(for: item)
        guard !Task.isCancelled else { return }

        if isExtended {
            await setupRemoteExtendedStream(for: validItem)
        } else {
            await setupRemoteNativeStream(for: validItem)
        }
    }

    private func setupRemoteNativeStream(for validItem: MediaItem) async {
        engineKind = .native
        let streamURL = SMBAVAssetResourceLoaderDelegate.makeStreamURL(fileName: validItem.name)
        let client = await resolvePlaybackSMBClient()
        guard !Task.isCancelled, currentlyLoadedItem?.id == validItem.id else { return }
        guard validItem.size > 0,
              streamURL.scheme == SMBAVAssetResourceLoaderDelegate.scheme,
              let client else {
            presentPlaybackError(String(localized: .Strings.audioPlayerErrorOpenStream))
            return
        }

        let asset = AVURLAsset(url: streamURL)
        currentAsset = asset
        let delegate = SMBAVAssetResourceLoaderDelegate(
            client: client,
            share: validItem.shareName,
            path: validItem.smbRelativePath,
            fileName: validItem.name,
            fileSize: validItem.size,
            chunkSize: SMBAVAssetResourceLoaderDelegate.recommendedChunkSize(forFileSize: validItem.size)
        )
        loaderDelegate = delegate
        asset.resourceLoader.setDelegate(delegate, queue: playerResourceLoaderQueue)

        let playerItem = AVPlayerItem(asset: asset)
        playerItem.preferredForwardBufferDuration =
            SMBAVAssetResourceLoaderDelegate.recommendedForwardBufferDuration(forFileSize: validItem.size)
        setupNativeEngine(with: playerItem, for: validItem, isRemoteStream: true)
    }

    private func setupRemoteExtendedStream(for validItem: MediaItem) async {
        engineKind = .extended
        playbackState = .buffering

        if let server = await manager.clientActor.activeServerConnection(),
           let smbURL = VLCPlaybackOptions.makeSMBURL(
               host: server.host,
               share: validItem.shareName,
               relativePath: validItem.smbRelativePath
           ) {
            let password = await manager.password(for: server)
            guard !Task.isCancelled else { return }
            let options = VLCPlaybackOptions.forMedia(
                fileSize: validItem.size,
                username: server.username,
                password: password
            )
            setupExtendedEngine(with: smbURL, for: validItem, options: options)
            return
        }

        guard !Task.isCancelled else { return }
        presentPlaybackError(String(localized: .Strings.audioPlayerErrorStreamFormat))
    }

    private func resolvePlaybackSMBClient() async -> (any SMBClientProtocol)? {
        if let activeServer = await manager.clientActor.activeServerConnection() {
            if let existing = playbackSMBClient, await existing.server.id == activeServer.id {
                return existing
            }
            releasePlaybackSMBClient()
            let serverPassword = await manager.password(for: activeServer)
            guard !Task.isCancelled else { return nil }
            let dedicated = AMSMB2Client(server: activeServer, password: serverPassword, label: "audio-playback")
            playbackSMBClient = dedicated
            return dedicated
        }
        releasePlaybackSMBClient()
        return await manager.clientActor.activeClient()
    }

    private func releasePlaybackSMBClient() {
        guard let client = playbackSMBClient else { return }
        playbackSMBClient = nil
        Task {
            await client.disconnect()
        }
    }

    private func setupNativeEngine(
        with playerItem: AVPlayerItem,
        for item: MediaItem,
        isRemoteStream: Bool
    ) {
        engineKind = .native
        let avPlayer = AVPlayer()
        if isRemoteStream {
            avPlayer.automaticallyWaitsToMinimizeStalling = true
        }
        let native = AVPlayerEngine(player: avPlayer)
        nativeEngine = native
        engine = native

        native.onTimeUpdate = { [weak self] time in
            self?.handleTimeUpdate(time)
        }
        native.onDurationUpdate = { [weak self] duration in
            self?.handleDurationUpdate(duration)
        }
        native.onStateUpdate = { [weak self] state in
            self?.handleStateUpdate(state)
        }
        native.onError = { [weak self] error in
            self?.handleNativeFailure(error.localizedDescription)
        }
        native.onPlaybackEnded = { [weak self] in
            self?.next(fromCompletion: true)
        }

        native.volume = volume
        native.isMuted = isMuted
        native.playbackRate = playbackRate
        avPlayer.defaultRate = playbackRate

        native.load(playerItem: playerItem)
        native.play()

        if case .failed(let message) = native.playbackState {
            handleNativeFailure(message)
            return
        }
        playbackState = (isRemoteStream && avPlayer.timeControlStatus != .playing) ? .buffering : native.playbackState
        syncNowPlaying()
    }

    private func setupExtendedEngine(
        with url: URL,
        for item: MediaItem,
        options: VLCPlaybackOptions? = nil
    ) {
        engineKind = .extended
        let extended = TVVLCPlayerEngine()
        extendedEngine = extended
        engine = extended

        extended.onTimeUpdate = { [weak self] time in
            self?.handleTimeUpdate(time)
        }
        extended.onDurationUpdate = { [weak self] duration in
            self?.handleDurationUpdate(duration)
        }
        extended.onStateUpdate = { [weak self] state in
            self?.handleStateUpdate(state)
        }
        extended.onError = { [weak self] error in
            self?.presentPlaybackError(error.localizedDescription)
        }
        extended.onPlaybackEnded = { [weak self] in
            self?.next(fromCompletion: true)
        }

        extended.volume = volume
        extended.isMuted = isMuted
        extended.playbackRate = playbackRate

        extended.load(url: url, options: options)
        extended.play()
        playbackState = extended.playbackState
        syncNowPlaying()
    }

    private func handleTimeUpdate(_ time: Double) {
        guard time.isFinite && !time.isNaN else { return }
        currentPlaybackSeconds = time

        if totalDurationSeconds <= 0,
           let itemDuration = nativeEngine?.avPlayer.currentItem?.duration.seconds,
           itemDuration.isFinite && !itemDuration.isNaN && itemDuration > 0 {
            totalDurationSeconds = itemDuration
        }

        if engineKind == .extended, playbackState.isBuffering, engine?.isPlaying == true {
            playbackState = .playing
            syncNowPlaying()
        } else if abs(time - lastNowPlayingSyncTime) >= 5.0 {
            syncNowPlaying()
        }
    }

    private func handleDurationUpdate(_ duration: Double) {
        guard duration.isFinite && !duration.isNaN && duration >= 0 else { return }
        totalDurationSeconds = duration
        syncNowPlaying()
    }

    private func handleStateUpdate(_ state: PlayerPlaybackState) {
        playbackState = state
        if case .failed(let message) = state {
            handleNativeFailure(message)
            return
        }
        syncNowPlaying()
    }

    private func handleNativeFailure(_ message: String) {
        guard !hasAttemptedFallback, !isExplicitEngineOverride, engineKind == .native else {
            presentPlaybackError(message)
            return
        }
        hasAttemptedFallback = true
        let targetItem = currentlyLoadedItem ?? currentItem
        logw("Native audio player failed for item [redacted]; falling back to VLCKit")
        VideoPlaybackStore.shared.setPreferredEngine(.extended, for: targetItem)
        setupPlayer(for: targetItem, preferredEngine: .extended)
    }

    private func presentPlaybackError(_ rawMessage: String) {
        let sanitized = VideoPlayerErrorSanitizer.sanitize(rawMessage)
        errorMessage = sanitized
        playbackState = .failed(sanitized)
    }

    private func tearDownEngineOnly() {
        loadTask?.cancel()
        loadTask = nil

        loaderDelegate?.cancelAll()
        loaderDelegate = nil
        currentAsset?.cancelLoading()
        currentAsset = nil

        engine?.clearCallbacks()
        engine?.tearDown()
        nativeEngine = nil
        extendedEngine = nil
        engine = nil
    }

    // MARK: - Now Playing

    private func configureNowPlayingCallbacks() {
        nowPlaying.onPlay = { [weak self] in self?.play() }
        nowPlaying.onPause = { [weak self] in self?.pause() }
        nowPlaying.onTogglePlayPause = { [weak self] in self?.togglePlayPause() }
        nowPlaying.onNext = { [weak self] in self?.next() }
        nowPlaying.onPrevious = { [weak self] in self?.previous() }
        nowPlaying.onSeek = { [weak self] time in self?.seek(to: time) }
    }

    func syncNowPlaying() {
        lastNowPlayingSyncTime = currentPlaybackSeconds
        nowPlaying.updateNowPlaying(
            AudioNowPlayingMetadata(
                title: displayTitle,
                artist: folderDisplayName,
                duration: totalDurationSeconds,
                elapsed: currentPlaybackSeconds,
                rate: playbackRate,
                isPlaying: playbackState.isPlaying,
                artworkImage: coverImage
            )
        )
    }
}
