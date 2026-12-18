//
//  VideoSeekCoordinatorTests.swift
//  fichier
//

#if DEBUG
import Testing
import CoreMedia
@testable import Fichier

@Suite("VideoSeekCoordinator Tests")
@MainActor
struct VideoSeekCoordinatorTests {

    @Test("Initial state has zero generation and no active scrub")
    func initialState() {
        let coordinator = VideoSeekCoordinator()
        #expect(!coordinator.isScrubbingTimeline)
        #expect(!coordinator.isScrubbingWithGesture)
        #expect(!coordinator.isScrubbing)
        #expect(!coordinator.isSeekingFrame)
        #expect(!coordinator.isFinishingSeek)
        #expect(coordinator.seekGeneration == 0)
        #expect(coordinator.pendingSeekSeconds == nil)
    }

    @Test("Timeline scrubbing lifecycle")
    func timelineScrubbingLifecycle() {
        let coordinator = VideoSeekCoordinator()

        coordinator.startTimelineScrubbing(currentPlaybackSeconds: 42.0, isPlaying: false, player: nil)
        #expect(coordinator.isScrubbingTimeline)
        #expect(coordinator.isScrubbing)
        #expect(coordinator.lastSeekTargetSeconds == 42.0)
        #expect(!coordinator.wasPlayingBeforeScrub)

        coordinator.endTimelineScrubbing()
        #expect(!coordinator.isScrubbingTimeline)
        #expect(!coordinator.isScrubbing)
    }

    @Test("Timeline scrubbing with PlayerEngine")
    func timelineScrubbingWithEngine() {
        let coordinator = VideoSeekCoordinator()
        coordinator.startTimelineScrubbing(currentPlaybackSeconds: 30.0, isPlaying: true, engine: nil)
        #expect(coordinator.isScrubbingTimeline)
        #expect(coordinator.isScrubbing)
        #expect(coordinator.wasPlayingBeforeScrub)
        coordinator.endTimelineScrubbing()
        #expect(!coordinator.isScrubbing)
    }

    @Test("Gesture scrubbing lifecycle")
    func gestureScrubbingLifecycle() {
        let coordinator = VideoSeekCoordinator()

        coordinator.startGestureScrubbing(currentPlaybackSeconds: 15.5, isPlaying: true, player: nil)
        #expect(coordinator.isScrubbingWithGesture)
        #expect(coordinator.isScrubbing)
        #expect(coordinator.initialScrubTime == 15.5)
        #expect(coordinator.lastSeekTargetSeconds == 15.5)
        #expect(coordinator.wasPlayingBeforeScrub)

        coordinator.endGestureScrubbing()
        #expect(!coordinator.isScrubbingWithGesture)
        #expect(!coordinator.isScrubbing)
    }

    @Test("Live seek tolerance buckets scale by delta")
    func liveSeekToleranceBuckets() {
        let coordinator = VideoSeekCoordinator()
        coordinator.lastSeekTargetSeconds = 10.0

        let fineTolerance = coordinator.liveSeekTolerance(for: 10.4)
        #expect(fineTolerance.seconds == 0.5)

        let midTolerance = coordinator.liveSeekTolerance(for: 13.0)
        #expect(midTolerance.seconds == 1.5)

        let coarseTolerance = coordinator.liveSeekTolerance(for: 25.0)
        #expect(coarseTolerance.isPositiveInfinity)
    }

    @Test("Reset increments seekGeneration and clears state")
    func resetIncrementsGenerationAndClearsState() {
        let coordinator = VideoSeekCoordinator()
        coordinator.startTimelineScrubbing(currentPlaybackSeconds: 10, isPlaying: false, player: nil)
        #expect(coordinator.isScrubbing)

        let prevGeneration = coordinator.seekGeneration
        coordinator.reset()

        #expect(!coordinator.isScrubbingTimeline)
        #expect(!coordinator.isScrubbingWithGesture)
        #expect(!coordinator.isScrubbing)
        #expect(!coordinator.isSeekingFrame)
        #expect(!coordinator.isFinishingSeek)
        #expect(coordinator.pendingSeekSeconds == nil)
        #expect(coordinator.seekGeneration == prevGeneration + 1)
    }
}
#endif
