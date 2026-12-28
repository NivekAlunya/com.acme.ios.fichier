//
//  TVAudioPlayerViewModelTests.swift
//  FichierTVTests
//

#if DEBUG
import Foundation
import Testing
import FichierKit
@testable import FichierTV

@Suite("TVAudioPlayerViewModel Tests")
@MainActor
struct TVAudioPlayerViewModelTests {

    private func makeAudioItem(name: String, folder: String = "Album") -> MediaSourceItem {
        MediaSourceItem(
            id: "audio_\(name)",
            name: name,
            path: "/\(folder)/\(name)",
            type: .audio,
            sourceID: "smb_1"
        )
    }

    private func makeVideoItem(name: String) -> MediaSourceItem {
        MediaSourceItem(
            id: "video_\(name)",
            name: name,
            path: "/Album/\(name)",
            type: .video,
            sourceID: "smb_1"
        )
    }

    @Test("Filters non-audio items while preserving tapped audio track in mixed folder")
    func filtersOnlyAudioItemsInMixedFolder() {
        let video = makeVideoItem(name: "clip.mp4")
        let track1 = makeAudioItem(name: "01 - Intro.flac", folder: "My Album")
        let track2 = makeAudioItem(name: "02 - Finale.mp3", folder: "My Album")

        let vm = TVAudioPlayerViewModel(
            initialItem: track2,
            tracks: [video, track1, track2],
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        #expect(vm.tracks.map(\.id) == [track1.id, track2.id])
        #expect(vm.currentIndex == 1)
        #expect(vm.currentItem.id == track2.id)
        #expect(vm.displayTitle == "02 - Finale")
        #expect(vm.folderDisplayName == "My Album")
    }

    @Test("Preferred engine routes native vs extended audio formats")
    func preferredEngineRoutesAudioFormats() {
        let mp3 = makeAudioItem(name: "song.mp3")
        let flac = makeAudioItem(name: "lossless.flac")
        let opus = makeAudioItem(name: "voice.opus")
        let ogg = makeAudioItem(name: "track.ogg")

        let vm = TVAudioPlayerViewModel(
            initialItem: mp3,
            tracks: [mp3, flac, opus, ogg],
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        #expect(vm.preferredEngineKind(for: mp3) == .native)
        #expect(vm.preferredEngineKind(for: flac) == .native)
        #expect(vm.preferredEngineKind(for: opus) == .extended)
        #expect(vm.preferredEngineKind(for: ogg) == .extended)
    }

    @Test("Repeat mode cycling and queue navigation")
    func repeatModeAndQueueNavigation() {
        let track1 = makeAudioItem(name: "track1.mp3")
        let track2 = makeAudioItem(name: "track2.mp3")

        let vm = TVAudioPlayerViewModel(
            initialItem: track2,
            tracks: [track1, track2],
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        #expect(!vm.canGoNext)
        #expect(vm.canGoPrevious)

        vm.cycleRepeatMode()
        #expect(vm.repeatMode == .all)
        #expect(vm.canGoNext)

        vm.cycleRepeatMode()
        #expect(vm.repeatMode == .one)

        vm.cycleRepeatMode()
        #expect(vm.repeatMode == .off)
        #expect(!vm.canGoNext)
    }

    @Test("Previous rewinds after 3s and navigates earlier otherwise")
    func previousRewindsOrNavigates() {
        let track1 = makeAudioItem(name: "track1.mp3")
        let track2 = makeAudioItem(name: "track2.mp3")

        let vm = TVAudioPlayerViewModel(
            initialItem: track2,
            tracks: [track1, track2],
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        vm.currentTime = 8.0
        vm.previous()
        #expect(vm.currentIndex == 1)
        #expect(vm.currentTime == 0)

        vm.currentTime = 1.0
        vm.previous()
        #expect(vm.currentIndex == 0)
        #expect(vm.currentItem.id == track1.id)
    }

    @Test("Shuffle keeps current track first and visits remaining tracks")
    func shufflePreservesCurrentTrack() {
        let tracks = (1...4).map { makeAudioItem(name: "track\($0).mp3") }
        let vm = TVAudioPlayerViewModel(
            initialItem: tracks[2],
            tracks: tracks,
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        vm.toggleShuffle()
        #expect(vm.isShuffled)
        #expect(vm.currentIndex == 0)
        #expect(vm.currentItem.id == tracks[2].id)
        #expect(Set(vm.tracks.map(\.id)) == Set(tracks.map(\.id)))

        vm.toggleShuffle()
        #expect(!vm.isShuffled)
        #expect(vm.currentIndex == 2)
    }

    @Test("Completion behavior across off, all, and one repeat modes")
    func completionAcrossRepeatModes() {
        let track1 = makeAudioItem(name: "track1.mp3")
        let track2 = makeAudioItem(name: "track2.mp3")
        let vm = TVAudioPlayerViewModel(
            initialItem: track2,
            tracks: [track1, track2],
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        vm.currentTime = 42.0
        vm.next(fromCompletion: true)
        #expect(vm.currentIndex == 1)
        #expect(vm.playbackState == .paused)
        #expect(vm.currentTime == 0)

        vm.repeatMode = .all
        vm.next(fromCompletion: true)
        #expect(vm.currentIndex == 0)

        vm.currentTime = 18.0
        vm.repeatMode = .one
        vm.next(fromCompletion: true)
        #expect(vm.currentIndex == 0)
        #expect(vm.currentTime == 0)
    }

    @Test("switchEngine toggles between native and extended engines")
    func switchEngineTogglesKind() {
        let track = makeAudioItem(name: "song.mp3")
        let vm = TVAudioPlayerViewModel(
            initialItem: track,
            tracks: [track],
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        #expect(vm.activeEngineKind == .native)
        vm.switchEngine()
        #expect(vm.activeEngineKind == .extended)
        vm.switchEngine()
        #expect(vm.activeEngineKind == .native)
    }

    @Test("Shared playback client is not disconnected on release, while dedicated client is disconnected")
    func playbackClientOwnershipAndDisconnect() async {
        let track = makeAudioItem(name: "song.mp3")
        let vm = TVAudioPlayerViewModel(
            initialItem: track,
            tracks: [track],
            remoteCommandBridge: StubRemoteCommandBridge()
        )
        defer { vm.tearDown() }

        let server = SavedSMBConnection(host: "nas.local", username: "alice", lastConnected: Date(timeIntervalSince1970: 0))
        let sharedClient = DisconnectTrackingSMBClient()
        let sharesSource = SharesMediaSource(server: server, client: sharedClient)

        let acquired = vm.acquirePlaybackClient(from: sharesSource)
        #expect(acquired.client === sharedClient)
        #expect(!acquired.createdDedicated)
        #expect(!vm.ownsDedicatedPlaybackClient)

        vm.releaseDedicatedPlaybackClient()
        try? await Task.sleep(for: .milliseconds(30))
        #expect(vm.dedicatedPlaybackClient == nil)
        #expect(await sharedClient.disconnectCalls == 0)

        let dedicatedClient = DisconnectTrackingSMBClient()
        vm.dedicatedPlaybackClient = dedicatedClient
        vm.ownsDedicatedPlaybackClient = true
        vm.releaseDedicatedPlaybackClient()
        #expect(vm.dedicatedPlaybackClient == nil)
        #expect(!vm.ownsDedicatedPlaybackClient)

        for _ in 0..<50 {
            if await dedicatedClient.disconnectCalls == 1 { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(await dedicatedClient.disconnectCalls == 1)
    }
}
#endif
