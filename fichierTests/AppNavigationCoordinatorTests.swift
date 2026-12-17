//
//  AppNavigationCoordinatorTests.swift
//  fichierTests
//
//  Created for Fichier Navigation.
//

import SwiftUI
import Testing
import FichierKit
@testable import Fichier

@Suite("AppNavigationCoordinator Tests")
@MainActor
struct AppNavigationCoordinatorTests {
    private func makeFolder(
        name: String,
        path: String,
        locationID: String = "smb_1",
        rootName: String = "Share"
    ) -> MediaItem {
        MediaItem(
            locationID: locationID,
            name: name,
            rootName: rootName,
            path: path,
            isDirectory: true
        )
    }

    private func makeMedia(name: String, path: String) -> MediaItem {
        MediaItem(
            locationID: "smb_1",
            name: name,
            rootName: "Share",
            path: path,
            isDirectory: false
        )
    }

    @Test("Opening root folder resets stack and switches compact column to detail")
    func openRootFolderResetsStack() {
        let coordinator = AppNavigationCoordinator()
        let root = makeFolder(name: "Share", path: "/")
        let child = makeFolder(name: "Photos", path: "/Photos")

        coordinator.openRootFolder(root)
        coordinator.pushFolder(child)
        #expect(coordinator.canNavigateUp)
        #expect(coordinator.activeFolder?.id == child.id)

        let anotherRoot = makeFolder(name: "Docs", path: "/", locationID: "smb_2", rootName: "Docs")
        coordinator.openRootFolder(anotherRoot)

        #expect(coordinator.rootFolder?.id == anotherRoot.id)
        #expect(!coordinator.canNavigateUp)
        #expect(coordinator.activeFolder?.id == anotherRoot.id)
        #expect(coordinator.preferredCompactColumn == .detail)
    }

    @Test("Push and pop manage stack hierarchy cleanly")
    func pushAndPopManageHierarchy() {
        let coordinator = AppNavigationCoordinator()
        let root = makeFolder(name: "Share", path: "/")
        let level1 = makeFolder(name: "2026", path: "/2026")
        let level2 = makeFolder(name: "Summer", path: "/2026/Summer")

        coordinator.openRootFolder(root)
        coordinator.pushFolder(level1)
        coordinator.pushFolder(level2)

        #expect(coordinator.router.path == [.folder(level1), .folder(level2)])
        #expect(coordinator.activeFolder?.id == level2.id)

        let popped = coordinator.popFolder()
        #expect(popped?.id == level1.id)
        #expect(coordinator.activeFolder?.id == level1.id)

        let returnedRoot = coordinator.popToRoot()
        #expect(returnedRoot?.id == root.id)
        #expect(!coordinator.canNavigateUp)
    }

    @Test("Sidebar deep folder selection reconstructs ancestor stack")
    func sidebarSelectionReconstructsAncestors() {
        let navigation = AppNavigationCoordinator()
        let folderCoordinator = FolderNavigationCoordinator()
        let nested = makeFolder(name: "Paris", path: "/Trips/2026/Paris")

        navigation.openFolderFromSidebar(nested, coordinator: folderCoordinator, in: [])

        #expect(navigation.rootFolder?.path == "/")
        #expect(navigation.router.path.map(\.folderItem.path) == [
            "/Trips",
            "/Trips/2026",
            "/Trips/2026/Paris"
        ])
        #expect(navigation.activeFolder?.id == nested.id)
        #expect(navigation.preferredCompactColumn == .detail)
    }

    @Test("Present viewer routes images, videos, and PDFs to dedicated contexts")
    func presentViewerRoutesByMediaType() {
        let coordinator = AppNavigationCoordinator()
        let photo = makeMedia(name: "img.jpg", path: "/img.jpg")
        let video = makeMedia(name: "clip.mp4", path: "/clip.mp4")
        let pdf = makeMedia(name: "doc.pdf", path: "/doc.pdf")
        let allItems = [photo, video, pdf]

        coordinator.presentViewer(for: photo, contextItems: allItems)
        #expect(coordinator.activePictureContext?.item.id == photo.id)
        #expect(!coordinator.shouldAutoStartSlideshow)

        coordinator.presentSlideshow(from: allItems)
        #expect(coordinator.activePictureContext?.item.id == photo.id)
        #expect(coordinator.shouldAutoStartSlideshow)

        coordinator.presentViewer(for: video, contextItems: allItems)
        #expect(coordinator.activeVideoContext?.item.id == video.id)

        #if !os(tvOS)
        coordinator.presentViewer(for: pdf, contextItems: allItems)
        #expect(coordinator.activePDFContext?.item.id == pdf.id)
        #endif
    }

    @Test("Finder path items list current folder down to root and support direct jump")
    func finderPathItemsAndDirectJump() {
        let navigation = AppNavigationCoordinator()
        let folderCoordinator = FolderNavigationCoordinator()
        let root = makeFolder(name: "Share", path: "/")
        let trips = makeFolder(name: "Trips", path: "/Trips")
        let year = makeFolder(name: "2026", path: "/Trips/2026")
        let paris = makeFolder(name: "Paris", path: "/Trips/2026/Paris")

        navigation.openRootFolder(root)
        navigation.pushFolder(trips)
        navigation.pushFolder(year)
        navigation.pushFolder(paris)

        let pathItems = navigation.finderPathItems(for: paris, coordinator: folderCoordinator, in: [])
        #expect(pathItems.map(\.path) == ["/Trips/2026/Paris", "/Trips/2026", "/Trips", "/"])

        navigation.navigateToFolderInStack(trips)
        #expect(navigation.router.path == [.folder(trips)])
        #expect(navigation.activeFolder?.id == trips.id)

        navigation.navigateToFolderInStack(root)
        #expect(navigation.router.isAtRoot)
        #expect(navigation.activeFolder?.id == root.id)
    }

    @Test("Mini player lifecycle transitions preserve and release video session")
    func miniPlayerLifecycleTransitions() {
        let navigation = AppNavigationCoordinator()
        let manager = StorageLocationManager()
        let video1 = MediaItem(name: "clip1.mp4", path: "/clip1.mp4", isDirectory: false)
        let video2 = MediaItem(name: "clip2.mp4", path: "/clip2.mp4", isDirectory: false)
        let photo = MediaItem(name: "pic.jpg", path: "/pic.jpg", isDirectory: false)

        navigation.presentVideo(manager: manager, item: video1, contextItems: [photo, video1, video2])
        let initialController = navigation.activeVideoController
        #expect(navigation.videoPresentationMode == .fullScreen)
        #expect(initialController != nil)
        #expect(navigation.activeVideoContext?.item.id == video1.id)
        #expect(initialController?.videos.map(\.id) == [video1.id, video2.id])

        navigation.minimizeVideoPlayer()
        #expect(navigation.videoPresentationMode == .mini)
        #expect(navigation.activeVideoContext == nil)
        #expect(navigation.activeMiniVideoContext?.item.id == video1.id)
        #expect(navigation.activeVideoController === initialController)

        navigation.presentVideo(manager: manager, item: video1, contextItems: [photo, video1, video2])
        #expect(navigation.videoPresentationMode == .fullScreen)
        #expect(navigation.activeVideoController === initialController)
        #expect(navigation.activeVideoContext?.item.id == video1.id)

        navigation.minimizeVideoPlayer()
        navigation.expandVideoPlayer()
        #expect(navigation.videoPresentationMode == .fullScreen)
        #expect(navigation.activeVideoContext?.item.id == video1.id)

        navigation.presentVideo(manager: manager, item: video2, contextItems: [video1, video2])
        #expect(navigation.videoPresentationMode == .fullScreen)
        #expect(navigation.activeVideoController !== initialController)
        #expect(navigation.activeVideoContext?.item.id == video2.id)

        navigation.closeVideoPlayer()
        #expect(navigation.videoPresentationMode == .hidden)
        #expect(navigation.activeVideoController == nil)
        #expect(navigation.activeVideoContext == nil)
        #expect(navigation.activeMiniVideoContext == nil)
    }
}
