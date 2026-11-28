//
//  StubVideoPlaybackStore.swift
//  FichierTVTests
//
//

import Foundation
import FichierKit

actor StubVideoPlaybackStore: VideoPlaybackStoreProtocol {
    private var positions: [String: Double] = [:]
    private(set) var finishedIDs: Set<String> = []

    init(initialPositions: [String: Double] = [:]) {
        self.positions = initialPositions
    }

    func savePlaybackPosition(itemID: String, time: Double, duration: Double) async {
        if duration > 0 && (duration - time) < 15.0 {
            positions.removeValue(forKey: itemID)
            finishedIDs.insert(itemID)
            return
        }
        guard time >= 10.0 else { return }
        positions[itemID] = time
    }

    func playbackPosition(for itemID: String) async -> Double? {
        positions[itemID]
    }

    func clearPlaybackPosition(for itemID: String) async {
        positions.removeValue(forKey: itemID)
        finishedIDs.remove(itemID)
    }

    func markPlaybackFinished(for itemID: String, duration: Double) async {
        positions.removeValue(forKey: itemID)
        finishedIDs.insert(itemID)
    }
}
