//
//  StubSlideshowSettingsStore.swift
//  FichierTVTests
//
//

import Foundation
import Synchronization
import FichierKit

final class StubSlideshowSettingsStore: SlideshowSettingsStoreProtocol {
    private struct State: Sendable {
        var interval: TimeInterval
        var style: SlideshowTransitionStyle
    }

    private let state: Mutex<State>

    init(interval: TimeInterval = 4.0, style: SlideshowTransitionStyle = .slide) {
        self.state = Mutex(State(interval: interval, style: style))
    }

    func loadInterval() -> TimeInterval {
        state.withLock { $0.interval }
    }

    func saveInterval(_ interval: TimeInterval) {
        state.withLock { $0.interval = interval }
    }

    func loadTransitionStyle() -> SlideshowTransitionStyle {
        state.withLock { $0.style }
    }

    func saveTransitionStyle(_ style: SlideshowTransitionStyle) {
        state.withLock { $0.style = style }
    }
}
