//
//  StorageLocationManagerTests.swift
//  fichier
//

#if DEBUG
import Testing
import PDFKit
@testable import Fichier

@Suite("StorageLocationManager Tests")
@MainActor
struct StorageLocationManagerTests {

    @Test("Root folder detection for SMB paths")
    func rootFolderDetectionForSMB() {
        let manager = StorageLocationManager()

        let rootSlash = MediaItem(
            locationID: "smb_1",
            name: "Share",
            rootName: "Share",
            path: "/",
            isDirectory: true
        )
        let rootEmpty = MediaItem(
            locationID: "smb_1",
            name: "Share",
            rootName: "Share",
            path: "",
            isDirectory: true
        )
        let subfolder = MediaItem(
            locationID: "smb_1",
            name: "Vacation",
            rootName: "Share",
            path: "/Vacation",
            isDirectory: true
        )

        #expect(manager.isRootFolder(rootSlash))
        #expect(manager.isRootFolder(rootEmpty))
        #expect(!manager.isRootFolder(subfolder))
    }

    @Test("Root folder detection for Local and Photos")
    func rootFolderDetectionForLocalAndPhotos() {
        let manager = StorageLocationManager()

        let localURL = URL(fileURLWithPath: "/var/mobile/Containers/Data/Folder")
        let localRoot = MediaItem(
            locationID: "local_1",
            name: "Folder",
            rootName: "Folder",
            path: "",
            isDirectory: true,
            localURL: localURL
        )
        let localSub = MediaItem(
            locationID: "local_1",
            name: "Sub",
            rootName: "Folder",
            path: "Sub",
            isDirectory: true,
            localURL: localURL.appendingPathComponent("Sub")
        )
        let photosRoot = MediaItem(
            locationID: StorageLocation.photosLocationID,
            name: "Photos",
            rootName: "Photos",
            path: "",
            isDirectory: true
        )
        let photosAlbum = MediaItem(
            locationID: StorageLocation.photosLocationID,
            name: "Album",
            rootName: "Photos",
            path: "album_id_123",
            isDirectory: true
        )

        #expect(manager.isRootFolder(localRoot))
        #expect(!manager.isRootFolder(localSub))
        #expect(manager.isRootFolder(photosRoot))
        #expect(!manager.isRootFolder(photosAlbum))
    }

    @Test("Derive parent folder for SMB paths")
    func deriveParentFolderForSMBPaths() {
        let manager = StorageLocationManager()

        let deepItem = MediaItem(
            locationID: "smb_1",
            name: "Level3",
            rootName: "Share",
            path: "/Level1/Level2/Level3",
            isDirectory: true
        )
        let parent = manager.deriveParentFolder(for: deepItem)
        #expect(parent != nil)
        #expect(parent?.name == "Level2")
        #expect(parent?.path == "/Level1/Level2")

        let midItem = MediaItem(
            locationID: "smb_1",
            name: "Level1",
            rootName: "Share",
            path: "/Level1",
            isDirectory: true
        )
        let rootParent = manager.deriveParentFolder(for: midItem)
        #expect(rootParent != nil)
        #expect(rootParent?.name == "Share")
        #expect(rootParent?.path == "/")
    }

    @Test("Derive parent folder sanitizes backslashes and traversal")
    func deriveParentFolderSanitizesBackslashesAndTraversal() {
        let manager = StorageLocationManager()

        let windowsItem = MediaItem(
            locationID: "smb_1",
            name: "SubFolder",
            rootName: "Share",
            path: "Folder\\SubFolder",
            isDirectory: true
        )
        let parent = manager.deriveParentFolder(for: windowsItem)
        #expect(parent != nil)
        #expect(parent?.name == "Folder")
        #expect(parent?.path == "/Folder")

        let traversalItem = MediaItem(
            locationID: "smb_1",
            name: "Target",
            rootName: "Share",
            path: "/Folder/./../Folder/Target",
            isDirectory: true
        )
        let safeParent = manager.deriveParentFolder(for: traversalItem)
        #expect(safeParent != nil)
        #expect(safeParent?.path == "/Folder/Folder")
    }

    @Test("Cached parent folder updates on selectedFolder change")
    func cachedParentFolderUpdatesOnSelectedFolderChange() {
        let manager = StorageLocationManager()

        let root = MediaItem(
            locationID: "smb_1",
            name: "Share",
            rootName: "Share",
            path: "/",
            isDirectory: true
        )
        let sub = MediaItem(
            locationID: "smb_1",
            name: "Photos",
            rootName: "Share",
            path: "/Photos",
            isDirectory: true
        )

        manager.folderTree = [root]
        manager.selectedFolder = root
        #expect(manager.parentFolder == nil)

        manager.selectedFolder = sub
        #expect(manager.parentFolder != nil)
        #expect(manager.parentFolder?.name == "Share")
    }

    @Test("Upgrading PDF thumbnail increments observable version token")
    func thumbnailVersionsIncrementOnUpgrade() async throws {
        let manager = StorageLocationManager()
        let item = MediaItem(
            locationID: "smb_1",
            name: "Doc.pdf",
            rootName: "Share",
            path: "/Doc.pdf",
            isDirectory: false
        )

        let initialVersion = manager.thumbnailVersions[item.id] ?? 0

        let pdfData = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: pdfData as CFMutableData))
        var mediaBox = CGRect(x: 0, y: 0, width: 200, height: 200)
        let context = try #require(CGContext(consumer: consumer, mediaBox: &mediaBox, nil))
        context.beginPage(mediaBox: &mediaBox)
        context.setFillColor(UIColor.blue.cgColor)
        context.fill(CGRect(x: 10, y: 10, width: 100, height: 100))
        context.endPage()
        context.closePDF()

        let doc = try #require(PDFDocument(data: pdfData as Data))
        await manager.upgradePDFThumbnail(for: item, from: doc)

        let updatedVersion = manager.thumbnailVersions[item.id] ?? 0
        #expect(updatedVersion == initialVersion + 1)
    }

    @Test("Invalidating current folder thumbnails increments version tokens")
    func invalidateCurrentFolderThumbnailsUpdatesVersions() async {
        let manager = StorageLocationManager()
        let item = MediaItem(
            locationID: "smb_1",
            name: "Report.pdf",
            rootName: "Share",
            path: "/Report.pdf",
            isDirectory: false
        )
        manager.pictures = [item]

        let initialVersion = manager.thumbnailVersions[item.id] ?? 0
        await manager.invalidateCurrentFolderThumbnails()

        let updatedVersion = manager.thumbnailVersions[item.id] ?? 0
        #expect(updatedVersion == initialVersion + 1)
    }

    @Test("selectShare updates selectedShare and selectedFolder")
    func selectShareUpdatesState() async {
        let manager = StorageLocationManager()
        let share = MediaItem(
            locationID: "smb_1",
            name: "Documents",
            rootName: "Documents",
            path: "",
            isDirectory: true
        )

        await manager.selectShare(share)

        #expect(manager.selectedShare?.name == "Documents")
        #expect(manager.selectedShare?.shareName == "Documents")
        #expect(manager.selectedFolder?.name == "Documents")
    }

    @Test("selectAndLoadFolder falls back to root share when tree is empty")
    func selectAndLoadFolderFallsBackToRootShareWhenTreeEmpty() async {
        let manager = StorageLocationManager()
        let smbLoc = StorageLocation(
            id: "smb_server_1",
            name: "HomeServer",
            subtitle: "192.168.1.10",
            kind: .smb
        )
        manager.currentLocation = smbLoc
        manager.folderTree = []

        let rootShare = MediaItem(
            locationID: "smb_server_1",
            name: "Media",
            rootName: "Media",
            path: "",
            isDirectory: true
        )

        await manager.selectAndLoadFolder(rootShare)

        #expect(manager.selectedShare?.name == "Media")
        #expect(manager.selectedShare?.shareName == "Media")
    }

    @Test("selectAndLoadFolder synthesizes root share for subfolder when tree is empty")
    func selectAndLoadFolderSynthesizesRootShareForSubfolderWhenTreeEmpty() async {
        let manager = StorageLocationManager()
        let smbLoc = StorageLocation(
            id: "smb_server_1",
            name: "HomeServer",
            subtitle: "192.168.1.10",
            kind: .smb
        )
        manager.currentLocation = smbLoc
        manager.folderTree = []

        let subfolder = MediaItem(
            locationID: "smb_server_1",
            name: "Photos",
            rootName: "Media",
            path: "/Photos",
            isDirectory: true
        )

        await manager.selectAndLoadFolder(subfolder)

        #expect(manager.selectedShare?.name == "Media")
        #expect(manager.selectedShare?.shareName == "Media")
        #expect(manager.selectedShare?.path == "")
    }

    @Test("Connection state transitions and disconnect reset state")
    func connectionStateTransitionsAndDisconnect() async {
        let manager = StorageLocationManager()
        #expect(manager.connectionState == .idle)
        #expect(!manager.isConnected)
        #expect(!manager.isLoading)

        manager.connectionState = .connecting
        #expect(manager.isLoading)
        #expect(!manager.isConnected)

        manager.connectionState = .connected
        #expect(manager.isConnected)
        #expect(!manager.isLoading)

        manager.connectionState = .failed("Network timeout")
        #expect(!manager.isConnected)
        #expect(manager.errorMessage == "Network timeout")

        await manager.disconnect()
        #expect(manager.connectionState == .idle)
        #expect(!manager.isConnected)
        #expect(manager.errorMessage == nil)
    }
}
#endif
