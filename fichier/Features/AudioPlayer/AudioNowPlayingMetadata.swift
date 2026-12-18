//
//  AudioNowPlayingMetadata.swift
//  fichier
//

import UIKit

/// Snapshot of track metadata and playback state published to `MPNowPlayingInfoCenter`.
public struct AudioNowPlayingMetadata: Sendable {
    public let title: String
    public let artist: String?
    public let duration: Double
    public let elapsed: Double
    public let rate: Float
    public let isPlaying: Bool
    public let artworkImage: UIImage?

    public init(
        title: String,
        artist: String?,
        duration: Double,
        elapsed: Double,
        rate: Float,
        isPlaying: Bool,
        artworkImage: UIImage?
    ) {
        self.title = title
        self.artist = artist
        self.duration = duration
        self.elapsed = elapsed
        self.rate = rate
        self.isPlaying = isPlaying
        self.artworkImage = artworkImage
    }
}
