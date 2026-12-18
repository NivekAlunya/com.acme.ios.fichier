//
//  AudioPlayerController+Queue.swift
//  fichier
//
//

import Foundation
import FichierKit

/// Queue ordering, shuffle, repeat, and track navigation helpers for `AudioPlayerController`.
extension AudioPlayerController {
    public var currentIndex: Int {
        tracks.firstIndex(where: { $0.id == currentItem.id }) ?? 0
    }

    public var hasMultipleTracks: Bool {
        tracks.count > 1
    }

    public var canGoNext: Bool {
        if repeatMode == .all || repeatMode == .one { return true }
        if isShuffled {
            guard let pos = shuffleOrder.firstIndex(of: currentIndex) else { return false }
            return pos + 1 < shuffleOrder.count
        }
        return currentIndex + 1 < tracks.count
    }

    public var canGoPrevious: Bool {
        if currentPlaybackSeconds > 3.0 { return true }
        if repeatMode == .all || repeatMode == .one { return true }
        if isShuffled {
            guard let pos = shuffleOrder.firstIndex(of: currentIndex) else { return false }
            return pos > 0
        }
        return currentIndex > 0
    }

    public func toggleShuffle() {
        isShuffled.toggle()
        rebuildShuffleOrder()
    }

    public func cycleRepeatMode() {
        repeatMode = repeatMode.nextMode
    }

    public func next(fromCompletion: Bool = false) {
        if fromCompletion && repeatMode == .one {
            seek(to: 0)
            play()
            return
        }

        guard let nextIndex = resolveNextIndex(wrapping: repeatMode == .all || !fromCompletion) else {
            if fromCompletion {
                playbackState = .paused
                currentPlaybackSeconds = 0
                engine?.seek(to: 0, precision: .exact)
                syncNowPlaying()
            }
            return
        }

        setupPlayer(for: tracks[nextIndex])
    }

    public func previous() {
        if currentPlaybackSeconds > 3.0 {
            seek(to: 0)
            return
        }
        guard let prevIndex = resolvePreviousIndex() else {
            seek(to: 0)
            return
        }
        setupPlayer(for: tracks[prevIndex])
    }

    // MARK: - Queue Ordering Helpers

    func rebuildShuffleOrder() {
        let indices = Array(tracks.indices)
        guard isShuffled, !indices.isEmpty else {
            shuffleOrder = indices
            return
        }
        let current = currentIndex
        var remaining = indices.filter { $0 != current }
        remaining.shuffle()
        shuffleOrder = [current] + remaining
    }

    private func resolveNextIndex(wrapping: Bool) -> Int? {
        guard !tracks.isEmpty else { return nil }
        if isShuffled {
            guard let pos = shuffleOrder.firstIndex(of: currentIndex) else { return shuffleOrder.first }
            if pos + 1 < shuffleOrder.count {
                return shuffleOrder[pos + 1]
            }
            return wrapping ? shuffleOrder.first : nil
        }
        let next = currentIndex + 1
        if next < tracks.count {
            return next
        }
        return wrapping ? 0 : nil
    }

    private func resolvePreviousIndex() -> Int? {
        guard !tracks.isEmpty else { return nil }
        if isShuffled {
            guard let pos = shuffleOrder.firstIndex(of: currentIndex) else { return shuffleOrder.first }
            if pos > 0 {
                return shuffleOrder[pos - 1]
            }
            return repeatMode == .all ? shuffleOrder.last : nil
        }
        let prev = currentIndex - 1
        if prev >= 0 {
            return prev
        }
        return repeatMode == .all ? tracks.count - 1 : nil
    }
}
