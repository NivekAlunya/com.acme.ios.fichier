//
//  FileOperationsTests.swift
//  fichierTests
//

#if DEBUG
import Foundation
import Testing
@testable import Fichier
import FichierKit
import UIKit

@Suite("FileOperations Tests")
@MainActor
final class FileOperationsTests {
    
    private let tempDirectory: URL

    init() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.tempDirectory = dir
    }

    deinit {
        try? FileManager.default.removeItem(at: tempDirectory)
    }
    
    @Test
    
    func createFolderSuccess() async throws {
        let actor = LocalStorageActor()
        let rootItem = MediaItem(
            locationID: "test_loc",
            name: "TempRoot",
            rootName: "TempRoot",
            path: "",
            isDirectory: true,
            localURL: tempDirectory
        )
        
        let createdFolder = try await actor.createFolder(named: "NewSubfolder", in: rootItem, locationID: "test_loc")
        
        #expect(createdFolder.name == "NewSubfolder")
        #expect(createdFolder.isDirectory)
        #expect(createdFolder.path == "NewSubfolder")
        let localURL = try #require(createdFolder.localURL)
        #expect(FileManager.default.fileExists(atPath: localURL.path))
    }
    
    @Test
    
    func createFolderInvalidNames() async {
        let actor = LocalStorageActor()
        let rootItem = MediaItem(
            locationID: "test_loc",
            name: "TempRoot",
            rootName: "TempRoot",
            path: "",
            isDirectory: true,
            localURL: tempDirectory
        )
        
        do {
            _ = try await actor.createFolder(named: "  ", in: rootItem, locationID: "test_loc")
            Issue.record("Expected invalid name error for whitespace")
        } catch let error as FileOperationError {
            if case .invalidName = error {
                // Success
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
        
        do {
            _ = try await actor.createFolder(named: "Invalid/Name", in: rootItem, locationID: "test_loc")
            Issue.record("Expected invalid name error for slashes")
        } catch let error as FileOperationError {
            if case .invalidName = error {
                // Success
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
        
        do {
            _ = try await actor.createFolder(named: "..", in: rootItem, locationID: "test_loc")
            Issue.record("Expected invalid name error for parent traversal ..")
        } catch let error as FileOperationError {
            if case .invalidName = error {
                // Success
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
        
        do {
            _ = try await actor.createFolder(named: ".", in: rootItem, locationID: "test_loc")
            Issue.record("Expected invalid name error for current directory .")
        } catch let error as FileOperationError {
            if case .invalidName = error {
                // Success
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }
    
    @Test
    
    func createFolderAlreadyExists() async throws {
        let actor = LocalStorageActor()
        let rootItem = MediaItem(
            locationID: "test_loc",
            name: "TempRoot",
            rootName: "TempRoot",
            path: "",
            isDirectory: true,
            localURL: tempDirectory
        )
        
        _ = try await actor.createFolder(named: "ExistingFolder", in: rootItem, locationID: "test_loc")
        
        do {
            _ = try await actor.createFolder(named: "ExistingFolder", in: rootItem, locationID: "test_loc")
            Issue.record("Expected already exists error")
        } catch let error as FileOperationError {
            if case .itemAlreadyExists = error {
                // Success
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }
    
    @Test
    
    func moveItemSuccess() async throws {
        let actor = LocalStorageActor()
        
        // Setup source and destination directories
        let folderA = tempDirectory.appendingPathComponent("FolderA", isDirectory: true)
        let folderB = tempDirectory.appendingPathComponent("FolderB", isDirectory: true)
        try FileManager.default.createDirectory(at: folderA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folderB, withIntermediateDirectories: true)
        
        let fileURL = folderA.appendingPathComponent("test.txt")
        try "sample content".write(to: fileURL, atomically: true, encoding: .utf8)
        
        let itemToMove = MediaItem(
            locationID: "test_loc",
            name: "test.txt",
            rootName: "TempRoot",
            path: "FolderA/test.txt",
            isDirectory: false,
            localURL: fileURL
        )
        
        let destFolderItem = MediaItem(
            locationID: "test_loc",
            name: "FolderB",
            rootName: "TempRoot",
            path: "FolderB",
            isDirectory: true,
            localURL: folderB
        )
        
        try await actor.moveItems([itemToMove], to: destFolderItem)
        
        #expect(!(FileManager.default.fileExists(atPath: fileURL.path)))
        let targetPath = folderB.appendingPathComponent("test.txt").path
        #expect(FileManager.default.fileExists(atPath: targetPath))
    }
    
    @Test
    
    func moveFolderCannotMoveIntoSelf() async throws {
        let actor = LocalStorageActor()
        
        let folderA = tempDirectory.appendingPathComponent("FolderA", isDirectory: true)
        let subFolder = folderA.appendingPathComponent("SubFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: subFolder, withIntermediateDirectories: true)
        
        let itemA = MediaItem(
            locationID: "test_loc",
            name: "FolderA",
            rootName: "TempRoot",
            path: "FolderA",
            isDirectory: true,
            localURL: folderA
        )
        
        let subItem = MediaItem(
            locationID: "test_loc",
            name: "SubFolder",
            rootName: "TempRoot",
            path: "FolderA/SubFolder",
            isDirectory: true,
            localURL: subFolder
        )
        
        // Cannot move into self
        do {
            try await actor.moveItems([itemA], to: itemA)
            Issue.record("Expected cannotMoveIntoSelf error")
        } catch let error as FileOperationError {
            if case .cannotMoveIntoSelf = error {
                // Success
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }
        
        // Cannot move into child subfolder
        do {
            try await actor.moveItems([itemA], to: subItem)
            Issue.record("Expected cannotMoveIntoSelf error")
        } catch let error as FileOperationError {
            if case .cannotMoveIntoSelf = error {
                // Success
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }
    
    @Test
    
    func moveItemsDuplicateFilenameBatchFails() async throws {
        let actor = LocalStorageActor()
        
        let folder1 = tempDirectory.appendingPathComponent("Folder1", isDirectory: true)
        let folder2 = tempDirectory.appendingPathComponent("Folder2", isDirectory: true)
        let destFolder = tempDirectory.appendingPathComponent("DestFolder", isDirectory: true)
        
        try FileManager.default.createDirectory(at: folder1, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder2, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destFolder, withIntermediateDirectories: true)
        
        let file1 = folder1.appendingPathComponent("conflict.txt")
        let file2 = folder2.appendingPathComponent("conflict.txt")
        try "content1".write(to: file1, atomically: true, encoding: .utf8)
        try "content2".write(to: file2, atomically: true, encoding: .utf8)
        
        let item1 = MediaItem(name: "conflict.txt", path: "Folder1/conflict.txt", isDirectory: false, localURL: file1)
        let item2 = MediaItem(name: "conflict.txt", path: "Folder2/conflict.txt", isDirectory: false, localURL: file2)
        let destItem = MediaItem(name: "DestFolder", path: "DestFolder", isDirectory: true, localURL: destFolder)
        
        do {
            try await actor.moveItems([item1, item2], to: destItem)
            Issue.record("Expected itemAlreadyExists error for intra-batch collision")
        } catch let error as FileOperationError {
            if case .itemAlreadyExists(let name) = error {
                #expect(name == "conflict.txt")
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        }
        
        // Ensure atomic pre-flight preserved original files
        #expect(FileManager.default.fileExists(atPath: file1.path))
        #expect(FileManager.default.fileExists(atPath: file2.path))
        #expect(!(FileManager.default.fileExists(atPath: destFolder.appendingPathComponent("conflict.txt").path)))
    }
    
    @Test
    
    @MainActor func storageLocationManagerCapabilities() {
        let manager = StorageLocationManager()
        
        // Photos
        manager.currentLocation = StorageLocation.photos
        #expect(!(manager.canManageCurrentFolder))
        
        let photoItem = MediaItem(
            name: "photo.jpg",
            path: "",
            isDirectory: false,
            phAssetIdentifier: "123"
        )
        #expect(!(manager.canManageItem(photoItem)))
        
        // Local Folder
        let savedFolder = SavedFolderLocation(name: "LocalDocs", bookmarkData: Data(), isICloud: false)
        manager.currentLocation = StorageLocation(folder: savedFolder)
        
        let localItem = MediaItem(
            name: "document.pdf",
            path: "document.pdf",
            isDirectory: false,
            localURL: URL(fileURLWithPath: "/tmp/doc.pdf")
        )
        #expect(manager.canManageItem(localItem))

        // SMB Location
        let smbConn = SavedSMBConnection(host: "192.168.1.10", username: "user", lastConnected: Date())
        manager.currentLocation = StorageLocation(smb: smbConn)
        
        let smbShareFolder = MediaItem(
            locationID: smbConn.id,
            name: "Media",
            rootName: "Media",
            path: "",
            isDirectory: true
        )
        manager.selectedFolder = smbShareFolder
        #expect(manager.canManageCurrentFolder)
        
        let smbFile = MediaItem(
            locationID: smbConn.id,
            name: "movie.mp4",
            rootName: "Media",
            path: "movie.mp4",
            isDirectory: false
        )
        #expect(manager.canManageItem(smbFile))
    }

    @Test

    func sMBClientActorFileOperations() async throws {
        let mockClient = MockSMBClient(shares: ["Media"])
        let server = SavedSMBConnection(host: "192.168.1.20", username: "admin", lastConnected: Date())
        let actor = SMBClientActor { _, _ in mockClient }

        _ = try await actor.connectAndListShares(server: server, password: "test")

        // Create folder
        let createdFolder = try await actor.createFolder(named: "NewFolder", inShare: "Media", atPath: "")
        #expect(createdFolder.name == "NewFolder")
        #expect(createdFolder.path == "/NewFolder")
        #expect(createdFolder.isDirectory)
        let created = await mockClient.createdDirectories
        #expect(created.count == 1)

        // Move item
        let sourceFile = MediaItem(
            locationID: server.id,
            name: "photo.jpg",
            rootName: "Media",
            path: "photo.jpg",
            isDirectory: false
        )
        try await actor.moveItems([sourceFile], to: createdFolder)
        let moved = await mockClient.movedItems
        #expect(moved.count == 1)
        #expect(moved.first?.from == "photo.jpg")
        #expect(moved.first?.to == "NewFolder/photo.jpg")

        // Delete item
        let movedFile = MediaItem(
            locationID: server.id,
            name: "photo.jpg",
            rootName: "Media",
            path: "NewFolder/photo.jpg",
            isDirectory: false
        )
        try await actor.deleteItems([movedFile])
        let removed = await mockClient.removedItems
        #expect(removed.count == 1)
        #expect(removed.first?.path == "NewFolder/photo.jpg")
    }

    @Test

    @MainActor func folderPickerTreeLazyLoading() async throws {
        let actor = LocalStorageActor()
        let rootItem = MediaItem(
            locationID: "test_loc",
            name: "TempRoot",
            rootName: "TempRoot",
            path: "",
            isDirectory: true,
            localURL: tempDirectory
        )

        // Create subfolder1 and subfolder2
        let sub1 = try await actor.createFolder(named: "FolderA", in: rootItem, locationID: "test_loc")
        _ = try await actor.createFolder(named: "FolderB", in: rootItem, locationID: "test_loc")
        // Create nested subfolder inside FolderA
        _ = try await actor.createFolder(named: "NestedUnderA", in: sub1, locationID: "test_loc")

        let manager = StorageLocationManager(worker: SMBClientActor(), localWorker: actor)
        let savedFolder = SavedFolderLocation(
            name: "TempRoot",
            bookmarkData: Data(),
            isICloud: false
        )
        manager.currentLocation = StorageLocation(folder: savedFolder)
        manager.folderTree = [rootItem]

        // 1. loadFolderPickerTree only loads immediate children of root (FolderA, FolderB)
        let pickerTree = try await manager.loadFolderPickerTree()
        #expect(pickerTree.count == 1)
        guard let rootInTree = pickerTree.first else {
            Issue.record("Missing root in picker tree")
            return
        }
        guard let rootChildren = rootInTree.children else {
            Issue.record("Missing root children")
            return
        }
        #expect(rootChildren.count == 2)
        let names = rootChildren.map { $0.name }.sorted()
        #expect(names == ["FolderA", "FolderB"])

        // Direct children have not been deeply crawled (their children are nil)
        guard let folderA = rootChildren.first(where: { $0.name == "FolderA" }) else {
            Issue.record("Missing FolderA")
            return
        }
        #expect(folderA.children == nil)

        // 2. Fetch subfolders for FolderA on demand
        let folderASubfolders = try await manager.fetchSubfoldersForPicker(at: folderA)
        #expect(folderASubfolders.count == 1)
        #expect(folderASubfolders.first?.name == "NestedUnderA")

        // 3. updateSubfoldersInTree attaches the lazy subfolders cleanly
        let updatedTree = manager.updateSubfoldersInTree(in: pickerTree, targetID: folderA.id, children: folderASubfolders)
        let updatedFolderA = updatedTree.first?.children?.first(where: { $0.name == "FolderA" })
        #expect(updatedFolderA?.children?.count == 1)
        #expect(updatedFolderA?.children?.first?.name == "NestedUnderA")
    }

    @Test

    @MainActor func deleteItemsRemovesInPlaceWithoutFullReload() async throws {
        let actor = LocalStorageActor()
        let file1URL = tempDirectory.appendingPathComponent("photo1.jpg")
        let file2URL = tempDirectory.appendingPathComponent("photo2.jpg")
        try Data("img1".utf8).write(to: file1URL)
        try Data("img2".utf8).write(to: file2URL)

        let item1 = MediaItem(
            locationID: "test_loc",
            name: "photo1.jpg",
            path: "photo1.jpg",
            isDirectory: false,
            localURL: file1URL
        )
        let item2 = MediaItem(
            locationID: "test_loc",
            name: "photo2.jpg",
            path: "photo2.jpg",
            isDirectory: false,
            localURL: file2URL
        )

        let manager = StorageLocationManager(worker: SMBClientActor(), localWorker: actor)
        let savedFolder = SavedFolderLocation(name: "TempRoot", bookmarkData: Data(), isICloud: false)
        manager.currentLocation = StorageLocation(folder: savedFolder)
        manager.selectedFolder = MediaItem(locationID: "test_loc", name: "TempRoot", path: "", isDirectory: true, localURL: tempDirectory)
        manager.pictures = [item1, item2]

        // Delete item1
        try await manager.deleteItems([item1])

        // Assert item1 is removed from manager.pictures without wiping other items
        #expect(manager.pictures.count == 1)
        #expect(manager.pictures.first?.id == item2.id)
        #expect(!(manager.isLoading))
        #expect(!(FileManager.default.fileExists(atPath: file1URL.path)))
        #expect(FileManager.default.fileExists(atPath: file2URL.path))
    }

    @Test

    @MainActor func removeNodesFromTree() {
        let child1 = MediaItem(locationID: "loc", name: "Child1", rootName: "Root", path: "Child1", isDirectory: true)
        let child2 = MediaItem(locationID: "loc", name: "Child2", rootName: "Root", path: "Child2", isDirectory: true)
        let parent = MediaItem(
            locationID: "loc",
            name: "Parent",
            rootName: "Root",
            path: "",
            isDirectory: true,
            children: [child1, child2]
        )
        let root = MediaItem(
            locationID: "loc",
            name: "Root",
            rootName: "Root",
            path: "/",
            isDirectory: true,
            children: [parent]
        )
        let manager = StorageLocationManager(worker: SMBClientActor(), localWorker: LocalStorageActor())

        // 1. Remove Child1 from nested hierarchy
        let updatedTree = manager.removeNodesFromTree(in: [root], targetIDs: [child1.id])
        let remainingChildren = updatedTree.first?.children?.first?.children
        #expect(remainingChildren?.count == 1)
        #expect(remainingChildren?.first?.id == child2.id)

        // 2. Remove Root
        let emptyTree = manager.removeNodesFromTree(in: updatedTree, targetIDs: [root.id])
        #expect(emptyTree.isEmpty)
    }

    @Test

    @MainActor func updateSubfoldersInTreePreservesEmptyArray() {
        let folder = MediaItem(locationID: "loc", name: "EmptyFolder", rootName: "Root", path: "EmptyFolder", isDirectory: true)
        let manager = StorageLocationManager(worker: SMBClientActor(), localWorker: LocalStorageActor())

        let updatedTree = manager.updateSubfoldersInTree(in: [folder], targetID: folder.id, children: [])
        guard let updatedFolder = updatedTree.first else {
            Issue.record("Missing updated folder")
            return
        }
        #expect(updatedFolder.children != nil)
        #expect(updatedFolder.children?.isEmpty == true)
    }

    @Test

    func localStorageActorDeleteFallbackOnNonTrashVolume() async throws {
        let actor = LocalStorageActor()
        let testFile = tempDirectory.appendingPathComponent("non_trash_test.txt")
        try Data("test".utf8).write(to: testFile)

        let item = MediaItem(
            locationID: "loc",
            name: "non_trash_test.txt",
            path: "non_trash_test.txt",
            isDirectory: false,
            localURL: testFile
        )

        try await actor.deleteItems([item])
        #expect(!(FileManager.default.fileExists(atPath: testFile.path)))
    }

    @Test

    @MainActor func moveItemsCrossStorageBoundaryFails() async {
        let manager = StorageLocationManager(worker: SMBClientActor(), localWorker: LocalStorageActor())

        let localItem = MediaItem(
            locationID: "local_loc",
            name: "file.txt",
            path: "file.txt",
            isDirectory: false,
            localURL: tempDirectory.appendingPathComponent("file.txt")
        )
        let smbItemA = MediaItem(
            locationID: "server1",
            name: "remote.jpg",
            rootName: "ShareA",
            path: "remote.jpg",
            isDirectory: false
        )
        let smbDestB = MediaItem(
            locationID: "server1",
            name: "DestFolder",
            rootName: "ShareB",
            path: "DestFolder",
            isDirectory: true
        )
        let localDest = MediaItem(
            locationID: "local_loc",
            name: "LocalDest",
            path: "LocalDest",
            isDirectory: true,
            localURL: tempDirectory.appendingPathComponent("LocalDest")
        )

        // 1. Moving local item to SMB destination must throw unsupportedStorage
        do {
            try await manager.moveItems([localItem], to: smbDestB)
            Issue.record("Expected unsupportedStorage error")
        } catch let error as FileOperationError {
            if case .unsupportedStorage = error {
                // Expected
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        // 2. Moving SMB item from ShareA to ShareB must throw unsupportedStorage
        do {
            try await manager.moveItems([smbItemA], to: smbDestB)
            Issue.record("Expected unsupportedStorage error")
        } catch let error as FileOperationError {
            if case .unsupportedStorage = error {
                // Expected
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        // 3. Moving SMB item to Local destination must throw unsupportedStorage
        do {
            try await manager.moveItems([smbItemA], to: localDest)
            Issue.record("Expected unsupportedStorage error")
        } catch let error as FileOperationError {
            if case .unsupportedStorage = error {
                // Expected
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test

    func renameItemLocalStorage() async throws {
        let actor = LocalStorageActor()
        let fileURL = tempDirectory.appendingPathComponent("old_name.txt")
        try Data("content".utf8).write(to: fileURL)

        let item = MediaItem(
            locationID: "local_loc",
            name: "old_name.txt",
            rootName: "TempRoot",
            path: "old_name.txt",
            isDirectory: false,
            localURL: fileURL
        )

        let renamed = try await actor.renameItem(item, to: "renamed.txt")
        #expect(renamed.name == "renamed.txt")
        #expect(renamed.path == "renamed.txt")
        #expect(!(FileManager.default.fileExists(atPath: fileURL.path)))
        let newURL = try #require(renamed.localURL)
        #expect(FileManager.default.fileExists(atPath: newURL.path))
    }

    @Test

    func renameFolderLocalStorage() async throws {
        let actor = LocalStorageActor()
        let folderURL = tempDirectory.appendingPathComponent("OldFolder")
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

        let item = MediaItem(
            locationID: "local_loc",
            name: "OldFolder",
            rootName: "TempRoot",
            path: "OldFolder",
            isDirectory: true,
            localURL: folderURL
        )

        let renamed = try await actor.renameItem(item, to: "NewFolder")
        #expect(renamed.name == "NewFolder")
        #expect(renamed.path == "NewFolder")
        #expect(renamed.isDirectory)
        #expect(!(FileManager.default.fileExists(atPath: folderURL.path)))
        let newURL = try #require(renamed.localURL)
        #expect(FileManager.default.fileExists(atPath: newURL.path))
    }

    @Test

    func renameItemInvalidNames() async throws {
        let actor = LocalStorageActor()
        let fileURL = tempDirectory.appendingPathComponent("test.txt")
        try Data("test".utf8).write(to: fileURL)

        let item = MediaItem(
            locationID: "local_loc",
            name: "test.txt",
            rootName: "TempRoot",
            path: "test.txt",
            isDirectory: false,
            localURL: fileURL
        )

        let invalidNames = ["", "  ", "sub/folder", "invalid:name", ".", "..", "sub\\folder", "star*file", "query?file", "quote\"file", "less<file", "greater>file", "pipe|file", "trailing."]
        for invalidName in invalidNames {
            do {
                _ = try await actor.renameItem(item, to: invalidName)
                Issue.record("Expected invalidName error for '\(invalidName)'")
            } catch let error as FileOperationError {
                if case .invalidName = error {
                    // Expected
                } else {
                    Issue.record("Expected invalidName but got \(error)")
                }
            } catch {
                Issue.record("Unexpected error: \(error)")
            }
        }
    }

    @Test

    func renameItemCollisionThrows() async throws {
        let actor = LocalStorageActor()
        let file1 = tempDirectory.appendingPathComponent("file1.txt")
        let file2 = tempDirectory.appendingPathComponent("file2.txt")
        try Data("1".utf8).write(to: file1)
        try Data("2".utf8).write(to: file2)

        let item = MediaItem(
            locationID: "local_loc",
            name: "file1.txt",
            rootName: "TempRoot",
            path: "file1.txt",
            isDirectory: false,
            localURL: file1
        )

        do {
            _ = try await actor.renameItem(item, to: "file2.txt")
            Issue.record("Expected itemAlreadyExists error")
        } catch let error as FileOperationError {
            if case .itemAlreadyExists = error {
                // Expected
            } else {
                Issue.record("Expected itemAlreadyExists but got \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test

    func renameItemSMB() async throws {
        let mockClient = MockSMBClient(shares: ["Media"])
        let server = SavedSMBConnection(host: "192.168.1.50", username: "admin", lastConnected: Date())
        let actor = SMBClientActor { _, _ in mockClient }

        _ = try await actor.connectAndListShares(server: server, password: "test")

        let sourceFile = MediaItem(
            locationID: server.id,
            name: "old_photo.jpg",
            rootName: "Media",
            path: "old_photo.jpg",
            isDirectory: false
        )

        let renamed = try await actor.renameItem(sourceFile, to: "new_photo.jpg")
        #expect(renamed.name == "new_photo.jpg")
        #expect(renamed.path == "new_photo.jpg")

        let moved = await mockClient.movedItems
        #expect(moved.count == 1)
        #expect(moved.first?.from == "old_photo.jpg")
        #expect(moved.first?.to == "new_photo.jpg")
    }

    @Test

    func renameItemCaseOnlyLocalStorage() async throws {
        let actor = LocalStorageActor()
        let fileURL = tempDirectory.appendingPathComponent("lowercase.txt")
        try Data("case-content".utf8).write(to: fileURL)

        let item = MediaItem(
            locationID: "local_loc",
            name: "lowercase.txt",
            rootName: "TempRoot",
            path: "lowercase.txt",
            isDirectory: false,
            localURL: fileURL
        )

        let renamed = try await actor.renameItem(item, to: "LowerCase.txt")
        #expect(renamed.name == "LowerCase.txt")
        let newURL = try #require(renamed.localURL)
        #expect(newURL.lastPathComponent == "LowerCase.txt")
        #expect(FileManager.default.fileExists(atPath: newURL.path))
    }

    @Test

    @MainActor func renameFolderTreeDescendantPaths() async throws {
        let folderA = tempDirectory.appendingPathComponent("FolderA")
        let subFolder = folderA.appendingPathComponent("SubFolder")
        let subSubFolder = subFolder.appendingPathComponent("SubSubFolder")
        try FileManager.default.createDirectory(at: subSubFolder, withIntermediateDirectories: true)

        let subSubFolderItem = MediaItem(
            locationID: "loc1",
            name: "SubSubFolder",
            rootName: "TempRoot",
            path: "FolderA/SubFolder/SubSubFolder",
            isDirectory: true,
            localURL: subSubFolder
        )
        let subFolderItem = MediaItem(
            locationID: "loc1",
            name: "SubFolder",
            rootName: "TempRoot",
            path: "FolderA/SubFolder",
            isDirectory: true,
            children: [subSubFolderItem],
            localURL: subFolder
        )
        let folderAItem = MediaItem(
            locationID: "loc1",
            name: "FolderA",
            rootName: "TempRoot",
            path: "FolderA",
            isDirectory: true,
            children: [subFolderItem],
            localURL: folderA
        )

        let actor = LocalStorageActor()
        let manager = StorageLocationManager(worker: SMBClientActor(), localWorker: actor)
        let savedFolder = SavedFolderLocation(name: "TempRoot", bookmarkData: Data(), isICloud: false)
        manager.currentLocation = StorageLocation(folder: savedFolder)
        manager.folderTree = [folderAItem]

        let renamed = try await manager.renameItem(folderAItem, to: "FolderB")
        #expect(renamed.name == "FolderB")
        #expect(renamed.path == "FolderB")

        let updatedTree = manager.folderTree
        let updatedRoot = try #require(updatedTree.first)
        #expect(updatedRoot.name == "FolderB")
        #expect(updatedRoot.path == "FolderB")

        let updatedChildren = try #require(updatedRoot.children)
        let updatedSub = try #require(updatedChildren.first)
        #expect(updatedSub.path == "FolderB/SubFolder")
        #expect(updatedSub.localURL?.lastPathComponent == "SubFolder")

        let updatedSubSub = try #require(updatedSub.children?.first)
        #expect(updatedSubSub.path == "FolderB/SubFolder/SubSubFolder")
        #expect(updatedSubSub.localURL?.lastPathComponent == "SubSubFolder")
    }

    @Test

    func downloadProgressThrottler() async {
        let throttler = DownloadProgressThrottler(minimumInterval: .milliseconds(50), minimumPercentDelta: 5)
        
        // Initial micro-step
        let report0 = await throttler.shouldReport(bytes: 10, total: 1000) // 1% < 5%
        #expect(!(report0))

        // Jump to 10%
        let report10 = await throttler.shouldReport(bytes: 100, total: 1000)
        #expect(report10)

        // Micro-step to 11% immediately
        let report11 = await throttler.shouldReport(bytes: 110, total: 1000)
        #expect(!(report11))

        // Completion always reports
        let reportComplete = await throttler.shouldReport(bytes: 1000, total: 1000)
        #expect(reportComplete)
    }

    @Test

    @MainActor func renameItemMigratesThumbnailCache() async throws {
        let fileURL = tempDirectory.appendingPathComponent("pic.jpg")
        try Data("dummy".utf8).write(to: fileURL)

        let item = MediaItem(
            locationID: "test_loc",
            name: "pic.jpg",
            rootName: "TempRoot",
            path: "pic.jpg",
            isDirectory: false,
            localURL: fileURL
        )

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10))
        let sampleImage = renderer.image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        }

        let oldDiskKey = MediaCacheManager.shared.thumbnailKey(for: item)
        MediaCacheManager.shared.saveThumbnail(sampleImage, for: oldDiskKey)
        #expect(MediaCacheManager.shared.hasThumbnail(for: oldDiskKey))

        let worker = SMBClientActor()
        let oldMemoryKey = "\(item.id)_thumb" as NSString
        worker.cacheThumbnail(sampleImage, forKey: oldMemoryKey)
        MediaDetailStore.shared.registerDetail("100x100", for: item.id)

        let actor = LocalStorageActor()
        let manager = StorageLocationManager(worker: worker, localWorker: actor)
        let savedFolder = SavedFolderLocation(name: "TempRoot", bookmarkData: Data(), isICloud: false)
        manager.currentLocation = StorageLocation(folder: savedFolder)
        manager.pictures = [item]

        let renamed = try await manager.renameItem(item, to: "pic2.jpg")
        #expect(renamed.name == "pic2.jpg")
        #expect(renamed.path == "pic2.jpg")

        // 1. Verify thumbnail versions was incremented
        #expect(manager.thumbnailVersions[renamed.id] == 1)

        // 2. Verify MediaDetailStore was migrated
        #expect(MediaDetailStore.shared.cachedDetail(for: renamed.id) == "100x100")

        // 3. Verify in-memory cache was migrated
        let newMemoryKey = "\(renamed.id)_thumb" as NSString
        #expect(worker.getCachedThumbnail(forKey: newMemoryKey) != nil)

        // 4. Verify disk cache was migrated
        let newDiskKey = MediaCacheManager.shared.thumbnailKey(for: renamed)
        #expect(MediaCacheManager.shared.hasThumbnail(for: newDiskKey))

        // 5. Verify downloadThumbnail succeeds and returns migrated thumbnail
        let loaded = await manager.downloadThumbnail(for: renamed)
        #expect(loaded != nil)
    }

    @Test

    @MainActor func updateDescendantPathsDeepHierarchy() {
        let manager = StorageLocationManager()
        let locationID = UUID().uuidString
        let baseURL = tempDirectory.appendingPathComponent("NewParent", isDirectory: true)

        let leafFile = MediaItem(
            locationID: locationID,
            name: "photo.jpg",
            rootName: "Root",
            path: "OldParent/Sub/Deep/photo.jpg",
            isDirectory: false,
            localURL: tempDirectory.appendingPathComponent("OldParent/Sub/Deep/photo.jpg")
        )
        let deepFolder = MediaItem(
            locationID: locationID,
            name: "Deep",
            rootName: "Root",
            path: "OldParent/Sub/Deep",
            isDirectory: true,
            children: [leafFile],
            localURL: tempDirectory.appendingPathComponent("OldParent/Sub/Deep", isDirectory: true)
        )
        let subFolder = MediaItem(
            locationID: locationID,
            name: "Sub",
            rootName: "Root",
            path: "OldParent/Sub",
            isDirectory: true,
            children: [deepFolder],
            localURL: tempDirectory.appendingPathComponent("OldParent/Sub", isDirectory: true)
        )

        let updated = manager.updateDescendantPaths(
            in: [subFolder],
            oldPathPrefix: "OldParent",
            newPathPrefix: "NewParent",
            newParentURL: baseURL
        )

        #expect(updated.count == 1)
        #expect(updated[0].path == "NewParent/Sub")
        #expect(updated[0].localURL == baseURL.appendingPathComponent("Sub", isDirectory: true))
        #expect(updated[0].children?[0].path == "NewParent/Sub/Deep")
        #expect(updated[0].children?[0].children?[0].path == "NewParent/Sub/Deep/photo.jpg")
        #expect(updated[0].children?[0].children?[0].localURL == baseURL.appendingPathComponent("Sub/Deep/photo.jpg", isDirectory: false))
    }

    @Test

    func renameItemRejectsForbiddenCharacters() async throws {
        let fileURL = tempDirectory.appendingPathComponent("valid.txt")
        try Data("hello".utf8).write(to: fileURL)

        let localActor = LocalStorageActor()
        let item = MediaItem(
            locationID: UUID().uuidString,
            name: "valid.txt",
            rootName: "Temp",
            path: "valid.txt",
            isDirectory: false,
            localURL: fileURL
        )

        let forbiddenNames = [
            "bad\\name.txt",
            "bad:name.txt",
            "bad?name.txt",
            "bad*name.txt",
            "bad/name.txt"
        ]

        for badName in forbiddenNames {
            do {
                _ = try await localActor.renameItem(item, to: badName)
                Issue.record("Expected renameItem to throw for forbidden name: \(badName)")
            } catch {
                // Expected to fail sanitization
            }
        }
    }
}
#endif
