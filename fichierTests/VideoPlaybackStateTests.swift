//
//  VideoPlaybackStateTests.swift
//  fichier
//

#if DEBUG
import Testing
import FichierKit
@testable import Fichier

@Suite("VideoPlaybackState Tests")
@MainActor
struct VideoPlaybackStateTests {

    @Test("PlayerPlaybackState equality")
    func playbackStateEquality() {
        #expect(PlayerPlaybackState.idle == PlayerPlaybackState.idle)
        #expect(PlayerPlaybackState.buffering == PlayerPlaybackState.buffering)
        #expect(PlayerPlaybackState.playing == PlayerPlaybackState.playing)
        #expect(PlayerPlaybackState.paused == PlayerPlaybackState.paused)
        #expect(PlayerPlaybackState.loading == PlayerPlaybackState.loading)
        #expect(PlayerPlaybackState.failed("error") == PlayerPlaybackState.failed("error"))

        #expect(PlayerPlaybackState.idle != PlayerPlaybackState.playing)
        #expect(PlayerPlaybackState.failed("error 1") != PlayerPlaybackState.failed("error 2"))
    }

    @Test("isPlaying property reflects active playback only")
    func isPlayingProperty() {
        #expect(PlayerPlaybackState.playing.isPlaying)
        #expect(!PlayerPlaybackState.idle.isPlaying)
        #expect(!PlayerPlaybackState.loading.isPlaying)
        #expect(!PlayerPlaybackState.buffering.isPlaying)
        #expect(!PlayerPlaybackState.paused.isPlaying)
        #expect(!PlayerPlaybackState.failed("error").isPlaying)
    }

    @Test("isBuffering property reflects loading and buffering states")
    func isBufferingProperty() {
        #expect(PlayerPlaybackState.buffering.isBuffering)
        #expect(PlayerPlaybackState.loading.isBuffering)

        #expect(!PlayerPlaybackState.idle.isBuffering)
        #expect(!PlayerPlaybackState.playing.isBuffering)
        #expect(!PlayerPlaybackState.paused.isBuffering)
        #expect(!PlayerPlaybackState.failed("error").isBuffering)
    }

    @Test("State machine transitions simulation")
    func stateTransitionsSimulation() {
        var state: PlayerPlaybackState = .idle
        #expect(state == .idle)

        state = .loading
        #expect(state.isBuffering)
        #expect(!state.isPlaying)

        state = .buffering
        #expect(state.isBuffering)
        #expect(!state.isPlaying)

        state = .playing
        #expect(!state.isBuffering)
        #expect(state.isPlaying)

        state = .paused
        #expect(!state.isBuffering)
        #expect(!state.isPlaying)

        state = .failed("Connection lost")
        #expect(!state.isBuffering)
        #expect(!state.isPlaying)
        if case .failed(let message) = state {
            #expect(message == "Connection lost")
        } else {
            Issue.record("Expected .failed state")
        }
    }
}
#endif
