//
//  AudioPlayerControllerTests.swift
//  fichierTests
//
//

#if DEBUG && canImport(XCTest)
import XCTest
import FichierKit
@testable import Fichier

@MainActor
final class AudioPlayerControllerTests: XCTestCase {
    private func makeAudioItem(name: String, folder: String = "Album") -> MediaItem {
        MediaItem(
            locationID: "loc_test",
            name: name,
            rootName: "Music",
            path: "\(folder)/\(name)",
            isDirectory: false
        )
    }

    func testInitialQueueStateAndMetadata() {
        let manager = StorageLocationManager()
        let track1 = makeAudioItem(name: "01 - Intro.flac", folder: "My Album")
        let track2 = makeAudioItem(name: "02 - Main.mp3", folder: "My Album")
        let controller = AudioPlayerController(
            manager: manager,
            tracks: [track1, track2],
            initialItem: track1
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        XCTAssertEqual(controller.currentIndex, 0)
        XCTAssertTrue(controller.hasMultipleTracks)
        XCTAssertEqual(controller.displayTitle, "01 - Intro")
        XCTAssertEqual(controller.folderDisplayName, "My Album")
        XCTAssertTrue(controller.canGoNext)
        XCTAssertFalse(controller.canGoPrevious)
        XCTAssertEqual(controller.repeatMode, .off)
        XCTAssertFalse(controller.isShuffled)
    }

    func testRepeatModeCyclingAndBoundaryNavigation() {
        let manager = StorageLocationManager()
        let track1 = makeAudioItem(name: "track1.mp3")
        let track2 = makeAudioItem(name: "track2.mp3")
        let controller = AudioPlayerController(
            manager: manager,
            tracks: [track1, track2],
            initialItem: track2
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        XCTAssertFalse(controller.canGoNext)
        XCTAssertTrue(controller.canGoPrevious)

        controller.cycleRepeatMode()
        XCTAssertEqual(controller.repeatMode, .all)
        XCTAssertTrue(controller.canGoNext)

        controller.cycleRepeatMode()
        XCTAssertEqual(controller.repeatMode, .one)
        XCTAssertTrue(controller.canGoNext)

        controller.cycleRepeatMode()
        XCTAssertEqual(controller.repeatMode, .off)
        XCTAssertFalse(controller.canGoNext)
    }

    func testNextAndCompletionBehaviorAcrossRepeatModes() {
        let manager = StorageLocationManager()
        let track1 = makeAudioItem(name: "track1.mp3")
        let track2 = makeAudioItem(name: "track2.mp3")
        let controller = AudioPlayerController(
            manager: manager,
            tracks: [track1, track2],
            initialItem: track1
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        controller.next(fromCompletion: false)
        XCTAssertEqual(controller.currentItem.id, track2.id)

        // End of queue with repeat .off pauses and resets playback position
        controller.currentPlaybackSeconds = 42
        controller.next(fromCompletion: true)
        XCTAssertEqual(controller.currentItem.id, track2.id)
        XCTAssertEqual(controller.playbackState, .paused)
        XCTAssertEqual(controller.currentPlaybackSeconds, 0)

        // Repeat .all wraps back to track1
        controller.repeatMode = .all
        controller.next(fromCompletion: true)
        XCTAssertEqual(controller.currentItem.id, track1.id)

        // Repeat .one restarts current track on completion without advancing
        controller.currentPlaybackSeconds = 18
        controller.repeatMode = .one
        controller.next(fromCompletion: true)
        XCTAssertEqual(controller.currentItem.id, track1.id)
        XCTAssertEqual(controller.currentPlaybackSeconds, 0)
    }

    func testPreviousRewindsAfterThreeSecondsAndNavigatesOtherwise() {
        let manager = StorageLocationManager()
        let track1 = makeAudioItem(name: "track1.mp3")
        let track2 = makeAudioItem(name: "track2.mp3")
        let controller = AudioPlayerController(
            manager: manager,
            tracks: [track1, track2],
            initialItem: track2
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        controller.currentPlaybackSeconds = 5.0
        controller.previous()
        XCTAssertEqual(controller.currentItem.id, track2.id)
        XCTAssertEqual(controller.currentPlaybackSeconds, 0)

        controller.currentPlaybackSeconds = 1.5
        controller.previous()
        XCTAssertEqual(controller.currentItem.id, track1.id)

        // Wrap to last track when repeatMode is .all
        controller.repeatMode = .all
        controller.currentPlaybackSeconds = 0.5
        controller.previous()
        XCTAssertEqual(controller.currentItem.id, track2.id)
    }

    func testShuffleKeepsCurrentTrackAndVisitsRemainingTracks() {
        let manager = StorageLocationManager()
        let tracks = (1...4).map { makeAudioItem(name: "track\($0).mp3") }
        let controller = AudioPlayerController(
            manager: manager,
            tracks: tracks,
            initialItem: tracks[1]
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        controller.toggleShuffle()
        XCTAssertTrue(controller.isShuffled)
        XCTAssertEqual(controller.currentItem.id, tracks[1].id)
        XCTAssertFalse(controller.canGoPrevious)
        XCTAssertTrue(controller.canGoNext)

        var visitedIDs: Set<String> = [controller.currentItem.id]
        for _ in 0..<3 {
            controller.next(fromCompletion: false)
            visitedIDs.insert(controller.currentItem.id)
        }
        XCTAssertEqual(visitedIDs.count, 4)
        XCTAssertFalse(controller.canGoNext)
    }
}
#endif
