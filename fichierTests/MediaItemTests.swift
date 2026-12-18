//
//  MediaItemTests.swift
//  fichier
//

#if DEBUG
import Foundation
import Testing
@testable import Fichier

@Suite("MediaItem Tests")
struct MediaItemTests {

    @Test("Identical MediaItems are equal")
    func mediaItemEqualityIdentical() {
        let date = Date()
        let item1 = MediaItem(
            locationID: "loc_1",
            name: "Folder",
            rootName: "Root",
            path: "/Folder",
            isDirectory: true,
            size: 1024,
            modifiedDate: date
        )
        let item2 = MediaItem(
            locationID: "loc_1",
            name: "Folder",
            rootName: "Root",
            path: "/Folder",
            isDirectory: true,
            size: 1024,
            modifiedDate: date
        )

        #expect(item1 == item2)
    }

    @Test("Equality detects name change")
    func mediaItemEqualityDetectsNameChange() {
        let item1 = MediaItem(locationID: "loc_1", name: "FolderA", rootName: "Root", path: "/FolderA", isDirectory: true)
        let item2 = MediaItem(locationID: "loc_1", name: "FolderB", rootName: "Root", path: "/FolderA", isDirectory: true)
        #expect(item1 != item2)
    }

    @Test("Equality detects child count change")
    func mediaItemEqualityDetectsChildCountChange() {
        let child1 = MediaItem(
            locationID: "loc_1",
            name: "SubA",
            rootName: "Root",
            path: "/Folder/SubA",
            isDirectory: true
        )
        let child2 = MediaItem(
            locationID: "loc_1",
            name: "SubB",
            rootName: "Root",
            path: "/Folder/SubB",
            isDirectory: true
        )

        let parent1 = MediaItem(
            locationID: "loc_1",
            name: "Folder",
            rootName: "Root",
            path: "/Folder",
            isDirectory: true,
            children: [child1]
        )
        let parent2 = MediaItem(
            locationID: "loc_1",
            name: "Folder",
            rootName: "Root",
            path: "/Folder",
            isDirectory: true,
            children: [child1, child2]
        )

        #expect(parent1 != parent2)
    }

    @Test("Equality detects immediate child content change")
    func mediaItemEqualityDetectsImmediateChildContentChange() {
        let childA = MediaItem(locationID: "loc_1", name: "SubA", rootName: "Root", path: "/Folder/SubA", isDirectory: true)
        let childB = MediaItem(locationID: "loc_1", name: "SubB", rootName: "Root", path: "/Folder/SubB", isDirectory: true)

        let parent1 = MediaItem(locationID: "loc_1", name: "Folder", rootName: "Root", path: "/Folder", isDirectory: true, children: [childA])
        let parent2 = MediaItem(locationID: "loc_1", name: "Folder", rootName: "Root", path: "/Folder", isDirectory: true, children: [childB])

        #expect(parent1 != parent2)
    }

    @Test("Equality detects child metadata change")
    func mediaItemEqualityDetectsChildMetadataChange() {
        let child1 = MediaItem(locationID: "loc_1", name: "Sub", rootName: "Root", path: "/Folder/Sub", isDirectory: false, size: 100)
        let child2 = MediaItem(locationID: "loc_1", name: "Sub", rootName: "Root", path: "/Folder/Sub", isDirectory: false, size: 200)

        let parent1 = MediaItem(locationID: "loc_1", name: "Folder", rootName: "Root", path: "/Folder", isDirectory: true, children: [child1])
        let parent2 = MediaItem(locationID: "loc_1", name: "Folder", rootName: "Root", path: "/Folder", isDirectory: true, children: [child2])

        #expect(parent1 != parent2)
    }

    @Test("Equality compares immediate children without deep recursion")
    func mediaItemEqualityDoesNotRecurseDeeply() {
        let child1 = MediaItem(locationID: "loc_1", name: "Sub", rootName: "Root", path: "/Folder/Sub", isDirectory: true)
        let child2 = MediaItem(locationID: "loc_1", name: "Sub", rootName: "Root", path: "/Folder/Sub", isDirectory: true)

        let parent1 = MediaItem(locationID: "loc_1", name: "Folder", rootName: "Root", path: "/Folder", isDirectory: true, children: [child1])
        let parent2 = MediaItem(locationID: "loc_1", name: "Folder", rootName: "Root", path: "/Folder", isDirectory: true, children: [child2])

        #expect(parent1 == parent2)
    }

    @Test("normalizedComponents handles mixed forward and backslashes")
    func normalizedComponentsHandlesMixedSeparators() {
        let item = MediaItem(
            locationID: "loc_1",
            name: "Photo",
            rootName: "Root",
            path: "/Folder/Sub\\Nested//Deep",
            isDirectory: true
        )
        let components = item.normalizedComponents.map(String.init)
        #expect(components == ["Folder", "Sub", "Nested", "Deep"])
    }
}
#endif
