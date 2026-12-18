//
//  AudioNowPlayingCoordinator.swift
//  fichier
//
//

import Foundation
import MediaPlayer
import UIKit

/// Coordinates `MPNowPlayingInfoCenter` metadata and `MPRemoteCommandCenter` lock-screen / Control Center actions.
@MainActor
public final class AudioNowPlayingCoordinator {
    private var commandTokens: [Any] = []
    private var isConfigured = false

    public var onPlay: (@MainActor () -> Void)?
    public var onPause: (@MainActor () -> Void)?
    public var onTogglePlayPause: (@MainActor () -> Void)?
    public var onNext: (@MainActor () -> Void)?
    public var onPrevious: (@MainActor () -> Void)?
    public var onSeek: (@MainActor (Double) -> Void)?

    public init() {}

    /// Registers remote command handlers once for the active audio session.
    public func configureRemoteCommands() {
        guard !isConfigured else { return }
        isConfigured = true

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true

        commandTokens.append(
            center.playCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.onPlay?()
                }
                return .success
            }
        )
        commandTokens.append(
            center.pauseCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.onPause?()
                }
                return .success
            }
        )
        commandTokens.append(
            center.togglePlayPauseCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.onTogglePlayPause?()
                }
                return .success
            }
        )
        commandTokens.append(
            center.nextTrackCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.onNext?()
                }
                return .success
            }
        )
        commandTokens.append(
            center.previousTrackCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.onPrevious?()
                }
                return .success
            }
        )
        commandTokens.append(
            center.changePlaybackPositionCommand.addTarget { [weak self] event in
                guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                    return .commandFailed
                }
                let targetTime = positionEvent.positionTime
                Task { @MainActor [weak self] in
                    self?.onSeek?(targetTime)
                }
                return .success
            }
        )
    }

    /// Updates Lock Screen and Control Center Now Playing metadata.
    public func updateNowPlaying(
        title: String,
        artist: String?,
        duration: Double,
        elapsed: Double,
        rate: Float,
        isPlaying: Bool,
        artworkImage: UIImage?
    ) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: max(0, elapsed)
        ]
        if let artist, !artist.isEmpty {
            info[MPMediaItemPropertyArtist] = artist
        }
        if duration.isFinite && duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if let artworkImage {
            info[MPMediaItemPropertyArtwork] = Self.makeArtwork(for: artworkImage)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MPMediaItemArtwork invokes its requestHandler on MPNowPlayingInfoCenter's background queue,
    // so the closure must be nonisolated rather than inheriting @MainActor isolation.
    private nonisolated static func makeArtwork(for image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in
            image
        }
    }

    /// Unregisters remote commands and clears Now Playing metadata.
    public func tearDown() {
        let center = MPRemoteCommandCenter.shared()
        for token in commandTokens {
            center.playCommand.removeTarget(token)
            center.pauseCommand.removeTarget(token)
            center.togglePlayPauseCommand.removeTarget(token)
            center.nextTrackCommand.removeTarget(token)
            center.previousTrackCommand.removeTarget(token)
            center.changePlaybackPositionCommand.removeTarget(token)
        }
        commandTokens.removeAll()
        isConfigured = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
