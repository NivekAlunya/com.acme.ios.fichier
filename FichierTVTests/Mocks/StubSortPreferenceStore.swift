//
//  StubSortPreferenceStore.swift
//  FichierTVTests
//
//

import Foundation
import Synchronization
import FichierKit

final class StubSortPreferenceStore: MediaSortPreferenceStoreProtocol {
    private let storage: Mutex<[String: MediaSortPreference]>

    init(initialPreferences: [String: MediaSortPreference] = [:]) {
        self.storage = Mutex(initialPreferences)
    }

    func savePreference(_ preference: MediaSortPreference, for sourceID: String) {
        storage.withLock { $0[sourceID] = preference }
    }

    func preference(for sourceID: String) -> MediaSortPreference? {
        storage.withLock { $0[sourceID] }
    }
}
