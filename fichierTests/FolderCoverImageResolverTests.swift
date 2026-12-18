//
//  FolderCoverImageResolverTests.swift
//  fichierTests
//
//

#if DEBUG
import Foundation
import Testing
import FichierKit
@testable import Fichier

@Suite("FolderCoverImageResolver Tests")
@MainActor
struct FolderCoverImageResolverTests {
    private func makeLocalFolder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FolderCoverImageResolverTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeLocalItem(name: String, in folder: URL) -> MediaItem {
        let url = folder.appendingPathComponent(name)
        return MediaItem(
            locationID: "local_test",
            name: name,
            rootName: "Music",
            path: "Music/\(name)",
            isDirectory: false,
            localURL: url
        )
    }

    @Test("Resolves local folder cover and caches matched item")
    func testResolvesLocalFolderCoverAndCachesResult() async throws {
        let resolver = FolderCoverImageResolver()
        let manager = StorageLocationManager()
        let folder = try makeLocalFolder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let audioURL = folder.appendingPathComponent("01 - Intro.flac")
        let coverURL = folder.appendingPathComponent("cover.jpg")
        try Data("audio".utf8).write(to: audioURL)
        try Data("img".utf8).write(to: coverURL)

        let audioItem = makeLocalItem(name: "01 - Intro.flac", in: folder)
        let resolved = await resolver.resolveCoverItem(for: audioItem, in: manager)
        #expect(resolved?.name == "cover.jpg")

        // Remove cover.jpg on disk; cached hit should still return cover.jpg
        try FileManager.default.removeItem(at: coverURL)
        let cached = await resolver.resolveCoverItem(for: audioItem, in: manager)
        #expect(cached?.name == "cover.jpg")
    }

    @Test("Does not negatively cache transient SMB failures")
    func testTransientSMBErrorIsNotNegativelyCached() async {
        let resolver = FolderCoverImageResolver()
        let manager = StorageLocationManager()
        let remoteAudio = MediaItem(
            locationID: "smb_test",
            name: "01 - Intro.mp3",
            rootName: "Music",
            path: "Music/Album/01 - Intro.mp3",
            isDirectory: false
        )

        // No active SMB client -> non-authoritative nil
        let first = await resolver.resolveCoverItem(for: remoteAudio, in: manager)
        #expect(first == nil)

        // Supplying a sibling cover image afterward should still resolve immediately
        let coverSibling = MediaItem(
            locationID: "smb_test",
            name: "cover.jpg",
            rootName: "Music",
            path: "Music/Album/cover.jpg",
            isDirectory: false
        )
        let second = await resolver.resolveCoverItem(
            for: remoteAudio,
            in: manager,
            siblingItems: [coverSibling]
        )
        #expect(second?.name == "cover.jpg")
    }

    @Test("Classifies audio MediaItem and kindRank")
    func testMediaItemAudioClassificationAndKindRank() {
        let image = MediaItem(locationID: "t", name: "photo.jpg", rootName: "r", path: "photo.jpg", isDirectory: false)
        let video = MediaItem(locationID: "t", name: "clip.mp4", rootName: "r", path: "clip.mp4", isDirectory: false)
        let audio = MediaItem(locationID: "t", name: "song.flac", rootName: "r", path: "song.flac", isDirectory: false)
        let pdf = MediaItem(locationID: "t", name: "doc.pdf", rootName: "r", path: "doc.pdf", isDirectory: false)

        #expect(audio.isAudio)
        #expect(!audio.isImage)
        #expect(image.kindRank == 0)
        #expect(video.kindRank == 1)
        #expect(audio.kindRank == 2)
        #expect(pdf.kindRank == 3)
    }
}
#endif
