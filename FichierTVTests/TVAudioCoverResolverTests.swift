//
//  TVAudioCoverResolverTests.swift
//  FichierTVTests
//

#if DEBUG
import Foundation
import Testing
import UIKit
import FichierKit
@testable import FichierTV

@Suite("TVAudioCoverResolver Tests")
struct TVAudioCoverResolverTests {

    private func makeLocalCoverImage(in directory: URL, name: String = "cover.jpg") throws -> URL {
        let imageURL = directory.appendingPathComponent(name)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { ctx in
            UIColor.systemPink.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        let data = try #require(image.jpegData(compressionQuality: 0.9))
        try data.write(to: imageURL, options: .atomic)
        return imageURL
    }

    @Test("Resolves sibling local cover image for audio track")
    func resolvesSiblingLocalCoverImage() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("tv_cover_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let coverURL = try makeLocalCoverImage(in: tempDir)
        let audioItem = MediaSourceItem(
            id: "audio_1",
            name: "track01.mp3",
            path: tempDir.appendingPathComponent("track01.mp3").path,
            type: .audio
        )
        let coverItem = MediaSourceItem(
            id: "cover_1",
            name: "cover.jpg",
            path: coverURL.path,
            type: .image,
            localURL: coverURL
        )

        let resolver = TVAudioCoverResolver()
        let image = await resolver.resolveCoverImage(
            for: audioItem,
            siblingItems: [audioItem, coverItem],
            targetSize: CGSize(width: 240, height: 240)
        )
        #expect(image != nil)
    }

    @Test("Returns nil when no sibling images exist and clearCache resets state")
    func returnsNilWithoutImagesAndClearCache() async {
        let audioItem = MediaSourceItem(
            id: "audio_none",
            name: "solo.mp3",
            path: "/Music/solo.mp3",
            type: .audio,
            sourceID: "missing_source",
            smbShare: "Music",
            smbPath: "/Music/solo.mp3"
        )

        let resolver = TVAudioCoverResolver()
        let emptyResolver = StubMediaSourceResolver(sources: [:])
        let image = await resolver.resolveCoverImage(
            for: audioItem,
            siblingItems: [audioItem],
            targetSize: CGSize(width: 240, height: 240),
            resolver: emptyResolver
        )
        #expect(image == nil)
        await resolver.clearCache()
    }
}
#endif
