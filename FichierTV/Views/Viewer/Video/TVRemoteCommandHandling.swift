//
//  TVRemoteCommandHandling.swift
//  FichierTV
//
//

import UIKit

/// Abstracts tvOS hardware/CEC media remote command registration (`<<`, `>>`, play, pause) for testability.
@MainActor
public protocol TVRemoteCommandHandling: AnyObject {
    func activate(callbacks: TVRemoteCommandCallbacks)
    func updateNowPlaying(
        title: String,
        currentTime: Double,
        duration: Double,
        isPlaying: Bool,
        artworkImage: UIImage?
    )
    func deactivate()
}

public extension TVRemoteCommandHandling {
    func updateNowPlaying(title: String, currentTime: Double, duration: Double, isPlaying: Bool) {
        updateNowPlaying(
            title: title,
            currentTime: currentTime,
            duration: duration,
            isPlaying: isPlaying,
            artworkImage: nil
        )
    }
}
