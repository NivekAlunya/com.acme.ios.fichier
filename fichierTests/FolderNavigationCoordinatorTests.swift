//
//  FolderNavigationCoordinatorTests.swift
//  fichierTests
//

#if DEBUG
import Foundation
import Testing
@testable import Fichier

@Suite("FolderNavigationCoordinator Tests")
@MainActor
struct FolderNavigationCoordinatorTests {

    private let coordinator = FolderNavigationCoordinator()

    @Test("Mutation revision increments on recordMutation")
    func mutationRevisionIncrements() {
        #expect(coordinator.mutationRevision == 0)
        coordinator.recordMutation()
        #expect(coordinator.mutationRevision == 1)
        coordinator.recordMutation()
        #expect(coordinator.mutationRevision == 2)
    }

    @Test("Root folder detection for SMB paths")
    func rootFolderDetectionForSMB() {
        let rootSlash = MediaItem(locationID: "smb_1", name: "Share", rootName: "Share", path: "/", isDirectory: true)
        let rootEmpty = MediaItem(locationID: "smb_1", name: "Share", rootName: "Share", path: "", isDirectory: true)
        let subfolder = MediaItem(locationID: "smb_1", name: "Vacation", rootName: "Share", path: "/Vacation", isDirectory: true)

        #expect(coordinator.isRootFolder(rootSlash))
        #expect(coordinator.isRootFolder(rootEmpty))
        #expect(!coordinator.isRootFolder(subfolder))
    }

    @Test("Root folder detection for Local and Photos")
    func rootFolderDetectionForLocalAndPhotos() {
        let localURL = URL(fileURLWithPath: "/tmp/Local")
        let localRoot = MediaItem(locationID: "loc_1", name: "Local", rootName: "Local", path: "", isDirectory: true, localURL: localURL)
        let localSub = MediaItem(locationID: "loc_1", name: "Sub", rootName: "Local", path: "Sub", isDirectory: true, localURL: localURL.appendingPathComponent("Sub"))
        let photosRoot = MediaItem(locationID: StorageLocation.photosLocationID, name: "Photos", rootName: "Photos", path: "", isDirectory: true)
        let photosAlbum = MediaItem(locationID: StorageLocation.photosLocationID, name: "Album", rootName: "Photos", path: "album_1", isDirectory: true)

        #expect(coordinator.isRootFolder(localRoot))
        #expect(!coordinator.isRootFolder(localSub))
        #expect(coordinator.isRootFolder(photosRoot))
        #expect(!coordinator.isRootFolder(photosAlbum))
    }

    @Test("Parent resolution from folder tree")
    func parentResolutionFromTree() {
        var parent = MediaItem(locationID: "smb_1", name: "Parent", rootName: "Share", path: "/Parent", isDirectory: true)
        let child = MediaItem(locationID: "smb_1", name: "Child", rootName: "Share", path: "/Parent/Child", isDirectory: true)
        parent.children = [child]

        let found = coordinator.findParentInTree(for: child, in: [parent])
        #expect(found?.id == parent.id)

        let resolved = coordinator.resolveParentFolder(for: child, in: [parent])
        #expect(resolved?.id == parent.id)
    }

    @Test("Find parent in deeply nested tree and return nil for missing target")
    func findParentInDeeplyNestedTreeAndMissingTarget() {
        let leaf = MediaItem(locationID: "smb_1", name: "Leaf", rootName: "Share", path: "/A/B/C/Leaf", isDirectory: true)
        var c = MediaItem(locationID: "smb_1", name: "C", rootName: "Share", path: "/A/B/C", isDirectory: true)
        c.children = [leaf]
        var b = MediaItem(locationID: "smb_1", name: "B", rootName: "Share", path: "/A/B", isDirectory: true)
        b.children = [c]
        var a = MediaItem(locationID: "smb_1", name: "A", rootName: "Share", path: "/A", isDirectory: true)
        a.children = [b]

        let foundParent = coordinator.findParentInTree(for: leaf, in: [a])
        #expect(foundParent?.id == c.id)

        let missing = MediaItem(locationID: "smb_1", name: "Missing", rootName: "Share", path: "/X/Y/Z", isDirectory: true)
        #expect(coordinator.findParentInTree(for: missing, in: [a]) == nil)
    }

    @Test("Derive parent folder for SMB paths")
    func deriveParentFolderForSMBPaths() {
        let deep = MediaItem(locationID: "smb_1", name: "Deep", rootName: "Share", path: "/A/B/Deep", isDirectory: true)
        let parent = coordinator.deriveParentFolder(for: deep)
        #expect(parent?.path == "/A/B")
        #expect(parent?.name == "B")

        let single = MediaItem(locationID: "smb_1", name: "Single", rootName: "Share", path: "/Single", isDirectory: true)
        let singleParent = coordinator.deriveParentFolder(for: single)
        #expect(singleParent?.path == "/")
        #expect(singleParent?.name == "Share")
    }

    @Test("Derive parent folder handles Windows backslashes and traversal")
    func deriveParentFolderForWindowsBackslashesAndTraversal() {
        let winPath = MediaItem(locationID: "smb_1", name: "SubFolder", rootName: "Share", path: "Folder\\SubFolder", isDirectory: true)
        let parent = coordinator.deriveParentFolder(for: winPath)
        #expect(parent?.path == "/Folder")
        #expect(parent?.name == "Folder")

        let traversalItem = MediaItem(locationID: "smb_1", name: "Target", rootName: "Share", path: "/Folder/./../Folder/Target", isDirectory: true)
        let safeParent = coordinator.deriveParentFolder(for: traversalItem)
        #expect(safeParent?.path == "/Folder/Folder")
    }

    @Test("Derive parent folder returns nil for empty or root path")
    func deriveParentFolderForEmptyOrRootPathReturnsNil() {
        let rootItem = MediaItem(locationID: "smb_1", name: "Share", rootName: "Share", path: "/", isDirectory: true)
        #expect(coordinator.deriveParentFolder(for: rootItem) == nil)

        let emptyItem = MediaItem(locationID: "smb_1", name: "Share", rootName: "Share", path: "", isDirectory: true)
        #expect(coordinator.deriveParentFolder(for: emptyItem) == nil)

        let traversalOnly = MediaItem(locationID: "smb_1", name: "Share", rootName: "Share", path: "/../../.", isDirectory: true)
        #expect(coordinator.deriveParentFolder(for: traversalOnly) == nil)
    }
}
#endif
