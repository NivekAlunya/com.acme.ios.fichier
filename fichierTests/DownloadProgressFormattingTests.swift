//
//  DownloadProgressFormattingTests.swift
//  fichierTests
//

#if DEBUG
import Testing
import Foundation
@testable import Fichier

@Suite("DownloadProgressFormatting Tests")
@MainActor
struct DownloadProgressFormattingTests {

    @Test("Localized percentage formatting across LTR and RTL locales")
    func localizedPercentageFormattingAcrossLocales() {
        let fraction = 0.42
        let testLocales = [
            "en_US",
            "fr_FR",
            "de_DE",
            "zh_Hans_CN",
            "ar_SA"
        ]

        for identifier in testLocales {
            let locale = Locale(identifier: identifier)
            let formatted = fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale))

            #expect(!formatted.isEmpty, "Formatted percentage should not be empty for locale \(identifier)")
            #expect(
                formatted.contains("42") || formatted.contains("٤٢"),
                "Formatted percentage should contain localized representation of 42 for locale \(identifier), got: \(formatted)"
            )
        }
    }

    @Test("Progress string interpolation includes byte counts and percentage")
    func progressStringInterpolation() {
        let bytes: Int64 = 42_000_000
        let totalBytes: Int64 = 100_000_000

        let readStr = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        let totalStr = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
        let percent = (Double(bytes) / Double(totalBytes)).formatted(.percent.precision(.fractionLength(0)))

        let singleItemMessage = String(
            localized: .Strings.galleryDownloadProgressBytes(readStr, totalStr, percent)
        )
        #expect(singleItemMessage.contains(readStr))
        #expect(singleItemMessage.contains(totalStr))
        #expect(singleItemMessage.contains(percent))

        let batchItemMessage = String(
            localized: .Strings.galleryDownloadBatchItemDetail(1, 3, "video.mov", readStr, totalStr, percent)
        )
        #expect(batchItemMessage.contains("1"))
        #expect(batchItemMessage.contains("3"))
        #expect(batchItemMessage.contains("video.mov"))
        #expect(batchItemMessage.contains(readStr))
        #expect(batchItemMessage.contains(percent))
    }

    @Test("Zero and full completion percentages render properly")
    func zeroAndFullCompletionPercentages() {
        let zeroPercent = (0.0).formatted(.percent.precision(.fractionLength(0)))
        let fullPercent = (1.0).formatted(.percent.precision(.fractionLength(0)))

        let zeroMessage = String(
            localized: .Strings.galleryDownloadProgressBytes("0 KB", "10 MB", zeroPercent)
        )
        let fullMessage = String(
            localized: .Strings.galleryDownloadProgressBytes("10 MB", "10 MB", fullPercent)
        )

        #expect(zeroMessage.contains(zeroPercent))
        #expect(fullMessage.contains(fullPercent))
    }
}
#endif
