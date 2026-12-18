//
//  VideoTrackManagerTests.swift
//  fichier
//

#if DEBUG
import Foundation
import Testing
import FichierKit
@testable import Fichier

@Suite("VideoTrackManager Tests")
@MainActor
struct VideoTrackManagerTests {

    @Test("Initial state has empty tracks and normal playback rate")
    func initialState() {
        let manager = VideoTrackManager()
        #expect(manager.availableAudios.isEmpty)
        #expect(manager.selectedAudioID == nil)
        #expect(manager.availableSubtitles.isEmpty)
        #expect(manager.selectedSubtitleID == nil)
        #expect(!manager.isSubtitlesEnabled)
        #expect(!manager.hasOptions)
        #expect(manager.playbackRate == .normal)
    }

    @Test("Reset clears loaded tracks and selections")
    func resetClearsState() {
        let manager = VideoTrackManager()
        let dummyURL = URL(fileURLWithPath: "/dev/null")
        let engine = TVVLCPlayerEngine()
        engine.load(url: dummyURL)

        manager.loadTracks(for: engine)
        manager.reset()

        #expect(manager.availableAudios.isEmpty)
        #expect(manager.selectedAudioID == nil)
        #expect(manager.availableSubtitles.isEmpty)
        #expect(manager.selectedSubtitleID == nil)
        #expect(!manager.isSubtitlesEnabled)
    }

    @Test("loadTracks prepends Off option and maps audio and subtitle tracks")
    func loadTracksPrependsOffOptionAndMapsAudioAndSubtitles() {
        let manager = VideoTrackManager()
        let engine = MockPlayerEngine()
        let audio0 = PlayerAudioTrack(id: "aud_0", title: "English")
        let audio1 = PlayerAudioTrack(id: "aud_1", title: "French")
        let sub0 = PlayerSubtitleTrack(id: "sub_0", title: "English SDH")
        engine.availableAudioTracks = [audio0, audio1]
        engine.selectedAudioTrack = audio1
        engine.availableSubtitleTracks = [sub0]
        engine.selectedSubtitleTrack = nil

        manager.loadTracks(for: engine)

        #expect(manager.availableAudios.map(\.id) == ["aud_0", "aud_1"])
        #expect(manager.selectedAudioID == "aud_1")
        #expect(manager.availableSubtitles.map(\.id) == ["sub_off", "sub_0"])
        #expect(manager.selectedSubtitleID == "sub_off")
        #expect(!manager.isSubtitlesEnabled)
        #expect(manager.hasOptions)
    }

    @Test("selectAudio updates selection on manager and engine")
    func selectAudioUpdatesSelection() {
        let manager = VideoTrackManager()
        let engine = MockPlayerEngine()
        let audio = PlayerAudioTrack(id: "vlc_audio_1_English", title: "English", languageCode: "en")
        let option = VideoTrackOption(id: audio.id, displayName: audio.title, playerAudioTrack: audio)

        manager.selectAudio(option: option, engine: engine)

        #expect(manager.selectedAudioID == audio.id)
        #expect(engine.selectedAudioTrack == audio)
    }

    @Test("selectSubtitle and toggleSubtitles update selection")
    func selectAndToggleSubtitleUpdatesSelection() {
        let manager = VideoTrackManager()
        let engine = MockPlayerEngine()
        let subtitle = PlayerSubtitleTrack(id: "vlc_sub_2_French", title: "French", languageCode: "fr")
        engine.availableSubtitleTracks = [subtitle]
        manager.loadTracks(for: engine)

        let subOption = VideoTrackOption(id: subtitle.id, displayName: subtitle.title, playerSubtitleTrack: subtitle)
        manager.selectSubtitle(option: subOption, engine: engine)

        #expect(manager.selectedSubtitleID == subtitle.id)
        #expect(manager.isSubtitlesEnabled)
        #expect(engine.selectedSubtitleTrack == subtitle)

        let offOption = VideoTrackOption(id: "sub_off", displayName: "Off", playerSubtitleTrack: nil)
        manager.selectSubtitle(option: offOption, engine: engine)

        #expect(manager.selectedSubtitleID == "sub_off")
        #expect(!manager.isSubtitlesEnabled)
        #expect(engine.selectedSubtitleTrack == nil)

        manager.toggleSubtitles(engine: engine)
        #expect(manager.selectedSubtitleID == subtitle.id)
        #expect(manager.isSubtitlesEnabled)
        #expect(engine.selectedSubtitleTrack == subtitle)
    }

    @Test("setPlaybackRate updates engine rate")
    func setPlaybackRateUpdatesEngine() {
        let manager = VideoTrackManager()
        let engine = MockPlayerEngine()

        manager.setPlaybackRate(.speed1_5, for: engine)

        #expect(manager.playbackRate == .speed1_5)
        #expect(abs(engine.playbackRate - 1.5) < 0.001)
    }
}
#endif
