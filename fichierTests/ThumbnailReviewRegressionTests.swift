//
//  ThumbnailReviewRegressionTests.swift
//  fichierTests
//

#if DEBUG
import Testing
import UIKit
import FichierKit
@testable import Fichier

@Suite("ThumbnailReviewRegression Tests", .serialized)
struct ThumbnailReviewRegressionTests {

    @Test("Thumbnail cache subPath and invalidation")
    func thumbnailCacheSubPathAndLegacyV7Cleanup() async {
        let manager = MediaCacheManager.shared
        let item = MediaItem(
            locationID: "test_loc",
            name: "clip.mp4",
            rootName: "share",
            path: "/videos/clip.mp4",
            isDirectory: false
        )

        #if DEBUG
        #expect(
            MediaCacheManager.thumbnailCacheSubPath(for: item.path, isVideo: true)
                == "/videos/clip.mp4_vidstream_v14"
        )
        #else
        #expect(
            MediaCacheManager.thumbnailCacheSubPath(for: item.path, isVideo: true)
                == "/videos/clip.mp4"
        )
        #endif
        #expect(
            MediaCacheManager.thumbnailCacheSubPath(for: "/photos/pic.jpg", isVideo: false)
                == "/photos/pic.jpg"
        )

        let currentKey = manager.thumbnailKey(for: item)

        let sampleImage = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        manager.saveThumbnail(sampleImage, for: currentKey)
        #expect(manager.hasThumbnail(for: currentKey))

        await manager.invalidateThumbnailCache(for: [item])
        #expect(!manager.hasThumbnail(for: currentKey))
    }

    @Test("Migrate thumbnail cache uses canonical subPath")
    func migrateThumbnailCacheUsesCanonicalSubPath() async {
        let manager = MediaCacheManager.shared
        let source = MediaItem(
            locationID: "test_loc",
            name: "old.mp4",
            rootName: "share",
            path: "/videos/old.mp4",
            isDirectory: false
        )
        let destination = MediaItem(
            locationID: "test_loc",
            name: "new.mp4",
            rootName: "share",
            path: "/videos/new.mp4",
            isDirectory: false
        )

        let sourceKey = manager.thumbnailKey(for: source)
        let destKey = manager.thumbnailKey(for: destination)

        let sampleImage = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { ctx in
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        manager.saveThumbnail(sampleImage, for: sourceKey)
        await manager.migrateThumbnailCache(from: source, to: destination)

        #expect(!manager.hasThumbnail(for: sourceKey))
        #expect(manager.hasThumbnail(for: destKey))

        await manager.invalidateThumbnailCache(for: [destination])
    }

    @Test("MediaItem preserves photoSubtype across conversions")
    func mediaItemPhotoSubtypePreservationAcrossConversions() {
        let sourceItem = MediaSourceItem(
            id: "smb_item_1",
            name: "burst.webp",
            path: "/photos/burst.webp",
            type: .image,
            size: 1024,
            sourceID: "loc_1",
            photoSubtype: .animated
        )

        let mediaItem = MediaItem(sourceItem: sourceItem, locationID: "loc_1", rootName: "share")
        #expect(mediaItem.photoSubtype == PhotoSubtype.animated)
        #expect(mediaItem.withSize(2048).photoSubtype == PhotoSubtype.animated)
        #expect(mediaItem.asMediaSourceItem.photoSubtype == PhotoSubtype.animated)
    }

    @Test("StorageLocationManager cachedThumbnail hits disk without network")
    @MainActor
    func storageLocationManagerCachedThumbnailHitsDiskWithoutNetwork() async {
        let storageManager = StorageLocationManager()
        let item = MediaItem(
            locationID: "test_cache_only",
            name: "poster.jpg",
            rootName: "share",
            path: "/photos/poster.jpg",
            isDirectory: false
        )

        await MediaCacheManager.shared.invalidateThumbnailCache(for: [item])
        let missing = await storageManager.cachedThumbnail(for: item)
        #expect(missing == nil)

        let diskKey = MediaCacheManager.shared.thumbnailKey(for: item, dimension: 260)
        let sampleImage = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image { ctx in
            ctx.fill(CGRect(x: 0, y: 0, width: 12, height: 12))
        }
        await MediaCacheManager.shared.saveThumbnailAsync(sampleImage, for: diskKey)

        let cached = await storageManager.cachedThumbnail(for: item, maxDimension: 260)
        #expect(cached != nil)

        await MediaCacheManager.shared.invalidateThumbnailCache(for: [item])
    }
}
#endif
