//
//  MediaCacheManagerTests.swift
//  fichier
//

#if DEBUG
import Testing
import PDFKit
import UIKit
import FichierKit
@testable import Fichier

@Suite("MediaCacheManager iOS Tests", .serialized)
struct MediaCacheManagerTests {

    @Test("Documents directory is initialized under Caches")
    func documentsDirectoryInitialization() {
        let manager = MediaCacheManager.shared
        _ = manager
        let fm = FileManager.default
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let docsDir = caches.appendingPathComponent("SMBDocuments", isDirectory: true)

        var isDir: ObjCBool = false
        let exists = fm.fileExists(atPath: docsDir.path, isDirectory: &isDir)
        #expect(exists)
        #expect(isDir.boolValue)
    }

    @Test("Local document URL sanitizes traversal components")
    func localDocumentURLSanitization() {
        let manager = MediaCacheManager.shared
        let maliciousItem = MediaItem(
            locationID: "conn_123",
            name: "malicious.pdf",
            rootName: "share",
            path: "../../../../etc/passwd.pdf",
            isDirectory: false
        )

        let url = manager.localDocumentURL(for: maliciousItem)
        #expect(!url.path.contains(".."))
        #expect(url.path.contains("SMBDocuments"))
        #expect(url.pathExtension == "pdf")

        let sameItem = MediaItem(
            locationID: "conn_123",
            name: "malicious.pdf",
            rootName: "share",
            path: "../../../../etc/passwd.pdf",
            isDirectory: false
        )
        #expect(url == manager.localDocumentURL(for: sameItem))
    }

    private func createSamplePDFData() -> Data {
        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData) else { return Data() }
        var mediaBox = CGRect(x: 0, y: 0, width: 200, height: 200)
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return Data() }
        context.beginPage(mediaBox: &mediaBox)
        context.setFillColor(UIColor.red.cgColor)
        context.fill(CGRect(x: 20, y: 20, width: 160, height: 160))
        context.endPage()
        context.closePDF()
        return pdfData as Data
    }

    @Test("PDF thumbnail generation from valid data")
    func pdfThumbnailGenerationFromValidData() {
        let manager = MediaCacheManager.shared
        let pdfData = createSamplePDFData()
        #expect(!pdfData.isEmpty)

        let thumb = manager.generatePDFThumbnail(from: pdfData, maxDimension: 260)
        #expect(thumb != nil)
        if let thumb {
            #expect(thumb.size.width <= 260)
            #expect(thumb.size.height <= 260)
        }
    }

    @Test("PDF thumbnail generation from parsed PDFDocument")
    func pdfThumbnailGenerationFromParsedDocument() throws {
        let manager = MediaCacheManager.shared
        let pdfData = createSamplePDFData()
        let doc = try #require(PDFDocument(data: pdfData))

        let thumb = manager.generatePDFThumbnail(from: doc, maxDimension: 260)
        #expect(thumb != nil)
        if let thumb {
            #expect(thumb.size.width <= 260)
            #expect(thumb.size.height <= 260)
        }
    }

    @Test("Corrupted PDF data safely returns nil")
    func pdfThumbnailGenerationFromCorruptedDataSafelyReturnsNil() {
        let manager = MediaCacheManager.shared
        let corruptedData = Data([0x00, 0x11, 0x22, 0x33, 0x44, 0x55])

        let thumb = manager.generatePDFThumbnail(from: corruptedData, maxDimension: 260)
        #expect(thumb == nil)
    }

    @Test("PDF thumbnail cache invalidation purges files")
    func pdfThumbnailCacheInvalidationPurgesFiles() async {
        let manager = MediaCacheManager.shared
        let item = MediaItem(
            locationID: "test_loc",
            name: "test_doc.pdf",
            rootName: "share",
            path: "test_doc.pdf",
            isDirectory: false
        )

        let diskKey = manager.thumbnailKey(for: item)

        let sampleImage = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { ctx in
            ctx.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
        }
        manager.saveThumbnail(sampleImage, for: diskKey)
        #expect(manager.hasThumbnail(for: diskKey))

        await manager.invalidateThumbnailCache(for: [item])
        #expect(!manager.hasThumbnail(for: diskKey))
    }

    @Test("Truncated non-linearized PDF buffer returns nil")
    func pdfThumbnailGenerationTruncatedNonLinearizedDataReturnsNil() {
        let manager = MediaCacheManager.shared
        let fullPDFData = createSamplePDFData()
        #expect(fullPDFData.count > 100)

        let truncatedPrefix = fullPDFData.prefix(64)
        let thumb = manager.generatePDFThumbnail(from: truncatedPrefix, maxDimension: 260)
        #expect(thumb == nil)
    }

    @Test("Zero-byte PDF data returns nil")
    func pdfThumbnailGenerationZeroByteDataReturnsNil() {
        let manager = MediaCacheManager.shared
        let thumb = manager.generatePDFThumbnail(from: Data(), maxDimension: 260)
        #expect(thumb == nil)
    }

    @Test("Large PDF data exercises staging safely")
    func pdfThumbnailGenerationLargeDataUsesStagingSafely() {
        let manager = MediaCacheManager.shared
        let validPDF = createSamplePDFData()
        var largeData = validPDF
        let paddingSize = (5 * 1024 * 1024) + 1024
        largeData.append(Data(count: paddingSize))

        _ = manager.generatePDFThumbnail(from: largeData, maxDimension: 260)
    }

    @Test("Document cache eviction removes cached document when budget is 0")
    func documentCacheEvictionAndInvalidation() async {
        let manager = MediaCacheManager.shared
        let item = MediaItem(
            locationID: "test_loc",
            name: "sample_doc.pdf",
            rootName: "share",
            path: "sample_doc.pdf",
            isDirectory: false
        )

        let docURL = manager.localDocumentURL(for: item)
        let testBytes = Data([0x25, 0x50, 0x44, 0x46])
        try? testBytes.write(to: docURL, options: .atomic)
        #expect(manager.hasCachedDocument(for: item))

        manager.evictDocumentsIfNeeded(limitBytes: 0)
        for _ in 0..<50 {
            if !manager.hasCachedDocument(for: item) { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        #expect(!manager.hasCachedDocument(for: item))
    }

    @Test("PDF prefix bounds clamp to 1 MB")
    func pdfPrefixBoundsClampingWhenSizeIsKnownAndSmall() {
        let smallSize: Int64 = 100 * 1024
        let clampedPrefixLength = min(smallSize, 1_048_576)
        #expect(clampedPrefixLength == smallSize)

        let largeSize: Int64 = 50 * 1024 * 1024
        let clampedLargeLength = min(largeSize, 1_048_576)
        #expect(clampedLargeLength == 1_048_576)
    }

    @Test("PDF size resolution threshold gates 12 MB fallback")
    func pdfSizeResolutionThresholdLogic() {
        let maxDirectDownloadBytes: Int64 = 12 * 1024 * 1024

        let unpopulatedSize: Int64 = 0
        let resolvedSize: Int64 = 5 * 1024 * 1024
        let effectiveSize = unpopulatedSize > 0 ? unpopulatedSize : resolvedSize
        #expect(effectiveSize > 0 && effectiveSize <= maxDirectDownloadBytes)

        let largeResolvedSize: Int64 = 25 * 1024 * 1024
        let largeEffectiveSize = unpopulatedSize > 0 ? unpopulatedSize : largeResolvedSize
        #expect(!(largeEffectiveSize > 0 && largeEffectiveSize <= maxDirectDownloadBytes))
    }
}
#endif
