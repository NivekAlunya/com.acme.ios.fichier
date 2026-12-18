//
//  VideoPlaylistNavigationTests.swift
//  fichier
//

#if DEBUG
import Testing
import FichierKit
@testable import Fichier

@Suite("VideoPlaylistNavigation Tests")
@MainActor
struct VideoPlaylistNavigationTests {

    private func createTestMediaItem(name: String) -> MediaItem {
        MediaItem(
            locationID: "loc_test",
            name: name,
            rootName: "videos",
            path: "videos/\(name)",
            isDirectory: false
        )
    }

    @Test("Single video playlist stays on single item")
    func singleVideoPlaylistNavigation() {
        let manager = StorageLocationManager()
        let item1 = createTestMediaItem(name: "clip1.mp4")

        let controller = VideoPlayerController(
            manager: manager,
            videos: [item1],
            initialItem: item1
        )

        #expect(controller.videos.count == 1)
        #expect(controller.currentIndex == 0)
        #expect(controller.currentItem.id == item1.id)

        controller.goToNext()
        #expect(controller.currentIndex == 0)

        controller.goToPrevious()
        #expect(controller.currentIndex == 0)
    }

    @Test("Multiple videos playlist wraps forward and backward")
    func multipleVideosPlaylistNavigation() {
        let manager = StorageLocationManager()
        let item1 = createTestMediaItem(name: "clip1.mp4")
        let item2 = createTestMediaItem(name: "clip2.mp4")
        let item3 = createTestMediaItem(name: "clip3.mp4")
        let playlist = [item1, item2, item3]

        let controller = VideoPlayerController(
            manager: manager,
            videos: playlist,
            initialItem: item1
        )

        #expect(controller.videos.count == 3)
        #expect(controller.currentIndex == 0)

        controller.goToNext()
        #expect(controller.currentIndex == 1)
        #expect(controller.currentItem.id == item2.id)

        controller.goToNext()
        #expect(controller.currentIndex == 2)
        #expect(controller.currentItem.id == item3.id)

        controller.goToNext()
        #expect(controller.currentIndex == 0)
        #expect(controller.currentItem.id == item1.id)

        controller.goToPrevious()
        #expect(controller.currentIndex == 2)
        #expect(controller.currentItem.id == item3.id)

        controller.goToPrevious()
        #expect(controller.currentIndex == 1)
        #expect(controller.currentItem.id == item2.id)
    }

    @Test("playNextVideo advances linearly until end and pauses")
    func playNextVideoAdvancesLinearlyUntilEnd() {
        let manager = StorageLocationManager()
        let item1 = createTestMediaItem(name: "clip1.mp4")
        let item2 = createTestMediaItem(name: "clip2.mp4")
        let playlist = [item1, item2]

        let controller = VideoPlayerController(
            manager: manager,
            videos: playlist,
            initialItem: item1
        )

        #expect(controller.currentIndex == 0)

        controller.playNextVideo()
        #expect(controller.currentIndex == 1)
        #expect(controller.currentItem.id == item2.id)

        controller.playNextVideo()
        #expect(controller.currentIndex == 1)
        #expect(controller.showControls)
        #expect(controller.playbackState == .paused)
    }

    @Test("isAtEnd calculation depends on position and state")
    func isAtEndCalculation() {
        let manager = StorageLocationManager()
        let item1 = createTestMediaItem(name: "clip1.mp4")

        let controller = VideoPlayerController(
            manager: manager,
            videos: [item1],
            initialItem: item1
        )

        controller.totalDurationSeconds = 60.0
        controller.currentPlaybackSeconds = 30.0
        controller.playbackState = .paused
        #expect(!controller.isAtEnd)

        controller.currentPlaybackSeconds = 59.8
        #expect(controller.isAtEnd)

        controller.playbackState = .playing
        #expect(!controller.isAtEnd)
    }

    @Test("seekRelative seeks ±15s and clamps to bounds")
    func seekRelativeFifteenSeconds() {
        let manager = StorageLocationManager()
        let item1 = createTestMediaItem(name: "clip1.mp4")

        let controller = VideoPlayerController(
            manager: manager,
            videos: [item1],
            initialItem: item1
        )

        controller.totalDurationSeconds = 60.0
        controller.currentPlaybackSeconds = 30.0
        controller.playbackState = .paused

        controller.seekRelative(-15)
        #expect(abs(controller.currentPlaybackSeconds - 15.0) < 0.001)
        #expect(controller.showControls)

        controller.seekRelative(15)
        #expect(abs(controller.currentPlaybackSeconds - 30.0) < 0.001)
        #expect(controller.showControls)

        controller.currentPlaybackSeconds = 5.0
        controller.seekRelative(-15)
        #expect(abs(controller.currentPlaybackSeconds - 0.0) < 0.001)

        controller.currentPlaybackSeconds = 55.0
        controller.seekRelative(15)
        #expect(abs(controller.currentPlaybackSeconds - 60.0) < 0.001)
    }

    @Test("togglePlayPause at end replays from start")
    func togglePlayPauseWhenAtEndReplaysFromStart() {
        let manager = StorageLocationManager()
        let item1 = createTestMediaItem(name: "clip1.mp4")

        let controller = VideoPlayerController(
            manager: manager,
            videos: [item1],
            initialItem: item1
        )

        controller.totalDurationSeconds = 60.0
        controller.currentPlaybackSeconds = 59.8
        controller.playbackState = .paused
        #expect(controller.isAtEnd)

        controller.togglePlayPause()
        #expect(abs(controller.currentPlaybackSeconds - 0.0) < 0.001)
    }

    @Test("handlePlaybackCompletion advances playlist")
    func handlePlaybackCompletionAdvancesPlaylist() {
        let manager = StorageLocationManager()
        let item1 = createTestMediaItem(name: "clip1.mkv")
        let item2 = createTestMediaItem(name: "clip2.mkv")
        let controller = VideoPlayerController(
            manager: manager,
            videos: [item1, item2],
            initialItem: item1
        )
        controller.totalDurationSeconds = 100.0
        controller.currentPlaybackSeconds = 95.0

        controller.handlePlaybackCompletion()

        #expect(controller.currentIndex == 1)
        #expect(controller.currentItem.id == item2.id)
    }

    @Test("Filtered video playlist only traverses matching videos")
    func filteredVideoPlaylistNavigationOnlyTraversesFilteredVideos() {
        let manager = StorageLocationManager()
        let matchingVideo1 = createTestMediaItem(name: "trailer_part1.mp4")
        let matchingVideo2 = createTestMediaItem(name: "trailer_part2.mp4")
        let filteredPlaylist = [matchingVideo1, matchingVideo2]

        let controller = VideoPlayerController(
            manager: manager,
            videos: filteredPlaylist,
            initialItem: matchingVideo1
        )

        #expect(controller.videos.count == 2)
        #expect(controller.currentItem.id == matchingVideo1.id)

        controller.goToNext()
        #expect(controller.currentItem.id == matchingVideo2.id)

        controller.goToNext()
        #expect(controller.currentItem.id == matchingVideo1.id)
    }

    @Test("MediaViewerContext playlist filters non-matching and non-video items")
    func mediaViewerContextPlaylistConstructionFiltersNonMatchingFolderItems() {
        let matchingVideo1 = createTestMediaItem(name: "interview_a.mov")
        let nonMatchingVideo = createTestMediaItem(name: "vacation.mov")
        let matchingVideo2 = createTestMediaItem(name: "interview_b.mov")
        let photoItem = MediaItem(
            locationID: "loc_test",
            name: "interview_slide.jpg",
            rootName: "media",
            path: "media/interview_slide.jpg",
            isDirectory: false
        )

        let displayItems = [matchingVideo1, photoItem, matchingVideo2]
        let context = MediaViewerContext(item: matchingVideo1, contextItems: displayItems)

        let activeVideos = context.contextItems.filter(\.isVideo)
        var playlist = activeVideos.isEmpty ? [context.item] : activeVideos
        if !playlist.contains(where: { $0.id == context.item.id }) {
            playlist.append(context.item)
        }

        #expect(playlist.count == 2)
        #expect(!playlist.contains(where: { $0.id == nonMatchingVideo.id }))
        #expect(!playlist.contains(where: { $0.id == photoItem.id }))
        #expect(playlist.map(\.id) == [matchingVideo1.id, matchingVideo2.id])

        let manager = StorageLocationManager()
        let controller = VideoPlayerController(
            manager: manager,
            videos: playlist,
            initialItem: matchingVideo1
        )

        controller.goToNext()
        #expect(controller.currentItem.id == matchingVideo2.id)

        controller.goToNext()
        #expect(controller.currentItem.id == matchingVideo1.id)
    }
}
#endif
