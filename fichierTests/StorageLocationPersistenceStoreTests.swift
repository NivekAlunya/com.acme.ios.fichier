//
//  StorageLocationPersistenceStoreTests.swift
//  fichierTests
//

#if DEBUG
import Foundation
import Testing
import FichierKit
@testable import Fichier

@Suite("StorageLocationPersistenceStore Tests", .serialized)
@MainActor
final class StorageLocationPersistenceStoreTests {

    private let testDefaults: UserDefaults
    private let store: StorageLocationPersistenceStore
    private let suiteName = "com.acme.ios.fichier.tests.persistence"

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        self.testDefaults = defaults
        self.store = StorageLocationPersistenceStore(userDefaults: defaults)
    }

    deinit {
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }

    @Test("Empty defaults return no saved SMB connections")
    func loadSavedConnectionsEmptyDefaults() {
        let connections = store.loadSavedConnections()
        #expect(connections.isEmpty)
    }

    @Test("Save, load, and remove SMB connection")
    func saveAndRetrieveSMBConnection() async throws {
        let updated = try await store.saveValidatedConnection(
            host: "192.168.1.100",
            user: "kevin",
            pass: "secret123",
            hostname: "MacMini",
            existingConnections: []
        )

        #expect(updated.count == 1)
        #expect(updated[0].host == "192.168.1.100")
        #expect(updated[0].username == "kevin")
        #expect(updated[0].hostname == "MacMini")

        let loaded = store.loadSavedConnections()
        #expect(loaded.count == 1)
        #expect(loaded[0].id == "kevin@192.168.1.100")

        let pass = await store.password(for: loaded[0])
        #expect(pass == "secret123")

        let cleaned = await store.removeSavedConnection(loaded[0], from: loaded)
        #expect(cleaned.isEmpty)
        #expect(store.loadSavedConnections().isEmpty)
    }

    @Test("Corrupted SMB connections data returns empty array")
    func corruptedConnectionsDataReturnsEmpty() {
        testDefaults.set(Data([0xFF, 0xFE, 0xFD]), forKey: "SavedSMBServerConnections_v2")
        let connections = store.loadSavedConnections()
        #expect(connections.isEmpty)
    }

    @Test("Empty defaults return no saved folder locations")
    func loadSavedFolderLocationsEmptyDefaults() {
        let locations = store.loadSavedFolderLocations()
        #expect(locations.isEmpty)
    }

    @Test("Add, update bookmark, and remove folder location")
    func addAndRemoveFolderLocation() {
        let location = SavedFolderLocation(
            id: "folder_1",
            name: "Downloads",
            bookmarkData: Data([0x01, 0x02, 0x03]),
            isICloud: false
        )

        let updated = store.addSavedFolderLocation(location, into: [])
        #expect(updated.count == 1)
        #expect(updated[0].id == "folder_1")
        #expect(updated[0].name == "Downloads")

        let loaded = store.loadSavedFolderLocations()
        #expect(loaded.count == 1)
        #expect(loaded[0].id == "folder_1")

        let newBookmark = Data([0x04, 0x05, 0x06])
        let afterUpdate = store.updateBookmarkData(newBookmark, for: location, in: loaded)
        #expect(afterUpdate[0].bookmarkData == newBookmark)

        let cleaned = store.removeSavedFolderLocation(location, from: afterUpdate)
        #expect(cleaned.isEmpty)
        #expect(store.loadSavedFolderLocations().isEmpty)
    }

    @Test("Corrupted folder locations data returns empty array")
    func corruptedFolderLocationsDataReturnsEmpty() {
        testDefaults.set(Data([0x12, 0x34, 0x56]), forKey: "SavedFolderLocations_v1")
        let locations = store.loadSavedFolderLocations()
        #expect(locations.isEmpty)
    }
}
#endif
