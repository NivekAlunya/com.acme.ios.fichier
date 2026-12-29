//
//  StubLayoutPreferenceStore.swift
//  FichierTVTests
//
//

import Foundation
import Synchronization
import FichierKit

final class StubLayoutPreferenceStore: MediaLayoutPreferenceStoreProtocol {
    private let storage: Mutex<[String: MediaSourceLayout]>

    init(initialLayouts: [String: MediaSourceLayout] = [:]) {
        self.storage = Mutex(initialLayouts)
    }

    func saveLayout(_ layout: MediaSourceLayout, for sourceID: String) {
        storage.withLock { $0[sourceID] = layout }
    }

    func layout(for sourceID: String) -> MediaSourceLayout? {
        storage.withLock { $0[sourceID] }
    }
}
