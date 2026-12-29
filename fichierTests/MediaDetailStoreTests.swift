//
//  MediaDetailStoreTests.swift
//  fichierTests
//

#if DEBUG
import Foundation
import Testing
import FichierKit
@testable import Fichier

@Suite("MediaDetailStore iOS Tests", .serialized)
@MainActor
struct MediaDetailStoreTests {

    private func makeIsolatedStore() -> (store: MediaDetailStore, url: URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("media_detail_ios_test_\(UUID().uuidString).json")
        return (MediaDetailStore(diskFileURL: url), url)
    }

    @Test("Duration formatting handles edge cases and hours")
    func durationFormatting() {
        #expect(MediaFormatHelper.formatDuration(0) == "")
        #expect(MediaFormatHelper.formatDuration(-15) == "")
        #expect(MediaFormatHelper.formatDuration(Double.nan) == "")
        #expect(MediaFormatHelper.formatDuration(Double.infinity) == "")

        #expect(MediaFormatHelper.formatDuration(12) == "00:12")
        #expect(MediaFormatHelper.formatDuration(165) == "02:45")
        #expect(MediaFormatHelper.formatDuration(3600) == "1:00:00")
        #expect(MediaFormatHelper.formatDuration(4530) == "1:15:30")
        #expect(MediaFormatHelper.formatDuration(Double.greatestFiniteMagnitude) == "")
        #expect(MediaFormatHelper.formatDuration(Double(Int.max) * 2) == "")
    }

    @Test("Dimensions formatting validates positive values")
    func dimensionsFormatting() {
        #expect(MediaFormatHelper.formatDimensions(width: 0, height: 0) == "")
        #expect(MediaFormatHelper.formatDimensions(width: -100, height: 200) == "")
        #expect(MediaFormatHelper.formatDimensions(width: 1920, height: 1080) == "1920 × 1080")
        #expect(MediaFormatHelper.formatDimensions(width: 3840, height: 2160) == "3840 × 2160")
    }

    @Test("Page count formatting singular and plural")
    func pageCountFormatting() {
        #expect(MediaFormatHelper.formatPageCount(0) == "")
        #expect(MediaFormatHelper.formatPageCount(-1) == "")
        #expect(MediaFormatHelper.formatPageCount(1) == "1 page")
        #expect(MediaFormatHelper.formatPageCount(12) == "12 pages")
    }

    @Test("MediaDetailStore cache registration and clearing")
    func mediaDetailStoreCacheAndRegistration() {
        let (store, url) = makeIsolatedStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let itemID = "item-img-99"

        #expect(store.cachedDetail(for: itemID) == nil)

        store.registerDetail("3840 × 2160", for: itemID)
        #expect(store.cachedDetail(for: itemID) == "3840 × 2160")

        store.clearCache()
        #expect(store.cachedDetail(for: itemID) == nil)
    }

    @Test("resolveDetail returns nil for folders")
    func resolveFolderReturnsNil() async {
        let (store, url) = makeIsolatedStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let folderItem = MediaSourceItem(
            id: "folder-test",
            name: "Vacation",
            path: "Vacation",
            type: .folder
        )

        let detail = await store.resolveDetail(for: folderItem)
        #expect(detail == nil)
    }

    @Test("resolveDetail returns nil for PDFs without backing file")
    func resolvePDFReturnsNil() async {
        let (store, url) = makeIsolatedStore()
        defer { try? FileManager.default.removeItem(at: url) }
        let pdfItem = MediaSourceItem(
            id: "pdf-test",
            name: "Doc.pdf",
            path: "Doc.pdf",
            type: .document
        )

        let detail = await store.resolveDetail(for: pdfItem)
        #expect(detail == nil)
    }

    @Test("VideoPlaybackStore registers duration with MediaDetailStore")
    func videoPlaybackStoreRegistersDurationWithDetailStore() {
        let store = MediaDetailStore.shared
        let videoItem = MediaItem(
            locationID: "smb_1",
            name: "clip.mp4",
            rootName: "Videos",
            path: "clip.mp4",
            isDirectory: false,
            size: 10240
        )

        VideoPlaybackStore.shared.savePosition(5.0, duration: 165.0, for: videoItem)

        let cached = store.cachedDetail(for: videoItem.id)
        #expect(cached == "02:45")
    }

    @Test("Concurrent resolution deduplicates in-flight tasks")
    func concurrentResolutionDeduplication() async {
        let (store, url) = makeIsolatedStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let folderItem = MediaSourceItem(
            id: "dedup-folder-ios",
            name: "Folder",
            path: "Folder",
            type: .folder
        )

        async let first = store.resolveDetail(for: folderItem)
        async let second = store.resolveDetail(for: folderItem)
        async let third = store.resolveDetail(for: folderItem)

        let (r1, r2, r3) = await (first, second, third)
        #expect(r1 == nil)
        #expect(r2 == nil)
        #expect(r3 == nil)
    }
}
#endif
