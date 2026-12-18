//
//  AudioPlayerControllerTests.swift
//  fichierTests
//

#if DEBUG
import Testing
import FichierKit
@testable import Fichier

@Suite("AudioPlayerController Tests")
@MainActor
struct AudioPlayerControllerTests {

    private func makeAudioItem(name: String, folder: String = "Album") -> MediaItem {
        MediaItem(
            locationID: "loc_test",
            name: name,
            rootName: "Music",
            path: "\(folder)/\(name)",
            isDirectory: false
        )
    }

    @Test("Initial queue state and metadata")
    func initialQueueStateAndMetadata() {
        let manager = StorageLocationManager()
        let track1 = makeAudioItem(name: "01 - Intro.flac", folder: "My Album")
        let track2 = makeAudioItem(name: "02 - Main.mp3", folder: "My Album")
        let controller = AudioPlayerController(
            manager: manager,
            tracks: [track1, track2],
            initialItem: track1
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        #expect(controller.currentIndex == 0)
        #expect(controller.hasMultipleTracks)
        #expect(controller.displayTitle == "01 - Intro")
        #expect(controller.folderDisplayName == "My Album")
        #expect(controller.canGoNext)
        #expect(!controller.canGoPrevious)
        #expect(controller.repeatMode == .off)
        #expect(!controller.isShuffled)
    }

    @Test("Repeat mode cycling updates boundary navigation")
    func repeatModeCyclingAndBoundaryNavigation() {
        let manager = StorageLocationManager()
        let track1 = makeAudioItem(name: "track1.mp3")
        let track2 = makeAudioItem(name: "track2.mp3")
        let controller = AudioPlayerController(
            manager: manager,
            tracks: [track1, track2],
            initialItem: track2
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        #expect(!controller.canGoNext)
        #expect(controller.canGoPrevious)

        controller.cycleRepeatMode()
        #expect(controller.repeatMode == .all)
        #expect(controller.canGoNext)

        controller.cycleRepeatMode()
        #expect(controller.repeatMode == .one)
        #expect(controller.canGoNext)

        controller.cycleRepeatMode()
        #expect(controller.repeatMode == .off)
        #expect(!controller.canGoNext)
    }

    @Test("Next and completion behavior across repeat modes")
    func nextAndCompletionBehaviorAcrossRepeatModes() {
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
        #expect(controller.currentItem.id == track2.id)

        controller.currentPlaybackSeconds = 42
        controller.next(fromCompletion: true)
        #expect(controller.currentItem.id == track2.id)
        #expect(controller.playbackState == .paused)
        #expect(controller.currentPlaybackSeconds == 0)

        controller.repeatMode = .all
        controller.next(fromCompletion: true)
        #expect(controller.currentItem.id == track1.id)

        controller.currentPlaybackSeconds = 18
        controller.repeatMode = .one
        controller.next(fromCompletion: true)
        #expect(controller.currentItem.id == track1.id)
        #expect(controller.currentPlaybackSeconds == 0)
    }

    @Test("Previous rewinds after 3s and navigates otherwise")
    func previousRewindsAfterThreeSecondsAndNavigatesOtherwise() {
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
        #expect(controller.currentItem.id == track2.id)
        #expect(controller.currentPlaybackSeconds == 0)

        controller.currentPlaybackSeconds = 1.5
        controller.previous()
        #expect(controller.currentItem.id == track1.id)

        controller.repeatMode = .all
        controller.currentPlaybackSeconds = 0.5
        controller.previous()
        #expect(controller.currentItem.id == track2.id)
    }

    @Test("Shuffle preserves current track and visits remaining tracks")
    func shuffleKeepsCurrentTrackAndVisitsRemainingTracks() {
        let manager = StorageLocationManager()
        let tracks = (1...4).map { makeAudioItem(name: "track\($0).mp3") }
        let controller = AudioPlayerController(
            manager: manager,
            tracks: tracks,
            initialItem: tracks[1]
        )
        defer { controller.tearDownPlayer(deactivateAudioSession: false) }

        controller.toggleShuffle()
        #expect(controller.isShuffled)
        #expect(controller.currentItem.id == tracks[1].id)
        #expect(!controller.canGoPrevious)
        #expect(controller.canGoNext)

        var visitedIDs: Set<String> = [controller.currentItem.id]
        for _ in 0..<3 {
            controller.next(fromCompletion: false)
            visitedIDs.insert(controller.currentItem.id)
        }
        #expect(visitedIDs.count == 4)
        #expect(!controller.canGoNext)
    }
}
#endif
