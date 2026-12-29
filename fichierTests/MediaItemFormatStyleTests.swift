//
//  MediaItemFormatStyleTests.swift
//  fichierTests
//

#if DEBUG
import Testing
import SwiftUI
@testable import Fichier
import FichierKit

@Suite("MediaItemFormatStyle Tests")
@MainActor
struct MediaItemFormatStyleTests {

    @Test("Labels resolve for PDF, GIF, video, and image formats")
    func labels() {
        let pdfItem = MediaItem(name: "document.pdf", path: "document.pdf", isDirectory: false)
        let gifItem = MediaItem(name: "animation.gif", path: "animation.gif", isDirectory: false)
        let mp4Item = MediaItem(name: "clip.mp4", path: "clip.mp4", isDirectory: false)
        let mkvItem = MediaItem(name: "movie.mkv", path: "movie.mkv", isDirectory: false)
        let pngItem = MediaItem(name: "photo.png", path: "photo.png", isDirectory: false)
        let jpgItem = MediaItem(name: "photo.jpg", path: "photo.jpg", isDirectory: false)
        let unnamedItem = MediaItem(name: "unknown", path: "unknown", isDirectory: false)

        #expect(MediaItemFormatStyle.label(for: pdfItem) == "PDF")
        #expect(MediaItemFormatStyle.label(for: gifItem) == "GIF")
        #expect(MediaItemFormatStyle.label(for: mp4Item) == "MP4")
        #expect(MediaItemFormatStyle.label(for: mkvItem) == "MKV")
        #expect(MediaItemFormatStyle.label(for: pngItem) == "PNG")
        #expect(MediaItemFormatStyle.label(for: jpgItem) == "JPG")
        #expect(MediaItemFormatStyle.label(for: unnamedItem) == "PHOTO")
    }

    @Test("Colors resolve by media format")
    func colors() {
        let pdfItem = MediaItem(name: "document.pdf", path: "document.pdf", isDirectory: false)
        let gifItem = MediaItem(name: "animation.gif", path: "animation.gif", isDirectory: false)
        let mp4Item = MediaItem(name: "clip.mp4", path: "clip.mp4", isDirectory: false)
        let mkvItem = MediaItem(name: "movie.mkv", path: "movie.mkv", isDirectory: false)
        let pngItem = MediaItem(name: "photo.png", path: "photo.png", isDirectory: false)
        let jpgItem = MediaItem(name: "photo.jpg", path: "photo.jpg", isDirectory: false)
        let heicItem = MediaItem(name: "photo.heic", path: "photo.heic", isDirectory: false)
        let webpItem = MediaItem(name: "photo.webp", path: "photo.webp", isDirectory: false)
        let dngItem = MediaItem(name: "photo.dng", path: "photo.dng", isDirectory: false)

        #expect(MediaItemFormatStyle.color(for: pdfItem) == Color(red: 0.90, green: 0.25, blue: 0.25))
        #expect(MediaItemFormatStyle.color(for: gifItem) == Color.orange)
        #expect(MediaItemFormatStyle.color(for: mp4Item) == Color.blue)
        #expect(MediaItemFormatStyle.color(for: mkvItem) == Color(red: 0.58, green: 0.28, blue: 0.88))
        #expect(MediaItemFormatStyle.color(for: pngItem) == Color.teal)
        #expect(MediaItemFormatStyle.color(for: jpgItem) == Color.green)
        #expect(MediaItemFormatStyle.color(for: heicItem) == Color.cyan)
        #expect(MediaItemFormatStyle.color(for: webpItem) == Color.orange)
        #expect(MediaItemFormatStyle.color(for: dngItem) == Color(red: 0.58, green: 0.28, blue: 0.88))
    }

    @Test("Pictogram SF Symbol names resolve by media type")
    func pictograms() {
        let videoItem = MediaItem(name: "clip.mp4", path: "clip.mp4", isDirectory: false)
        let photoItem = MediaItem(name: "photo.jpg", path: "photo.jpg", isDirectory: false)
        let pdfItem = MediaItem(name: "document.pdf", path: "document.pdf", isDirectory: false)

        #expect(MediaItemFormatStyle.pictogramName(for: videoItem) == "play.fill")
        #expect(MediaItemFormatStyle.pictogramName(for: photoItem) == "photo.fill")
        #expect(MediaItemFormatStyle.pictogramName(for: pdfItem) == "doc.text.fill")
    }

    @Test("formatInfo resolves tuple across edge cases")
    func formatInfo() {
        let pdfItem = MediaItem(name: "document.pdf", path: "document.pdf", isDirectory: false)
        let gifItem = MediaItem(name: "animation.gif", path: "animation.gif", isDirectory: false)
        let emptyExtItem = MediaItem(name: "unknown", path: "unknown", isDirectory: false)
        let uppercaseExtItem = MediaItem(name: "PHOTO.PNG", path: "PHOTO.PNG", isDirectory: false)
        let trailingPunctuationItem = MediaItem(name: "file.jpg..", path: "file.jpg..", isDirectory: false)
        let videoItem = MediaItem(name: "clip.mp4", path: "clip.mp4", isDirectory: false)

        let pdfInfo = MediaItemFormatStyle.formatInfo(for: pdfItem)
        #expect(pdfInfo.label == "PDF")
        #expect(pdfInfo.color == Color(red: 0.90, green: 0.25, blue: 0.25))
        #expect(pdfInfo.pictogramName == "doc.text.fill")

        let gifInfo = MediaItemFormatStyle.formatInfo(for: gifItem)
        #expect(gifInfo.label == "GIF")
        #expect(gifInfo.color == Color.orange)
        #expect(gifInfo.pictogramName == "play.square.stack")

        let emptyExtInfo = MediaItemFormatStyle.formatInfo(for: emptyExtItem)
        #expect(emptyExtInfo.label == "PHOTO")
        #expect(emptyExtInfo.color == Color(white: 0.30))
        #expect(emptyExtInfo.pictogramName == "photo.fill")

        let uppercaseExtInfo = MediaItemFormatStyle.formatInfo(for: uppercaseExtItem)
        #expect(uppercaseExtInfo.label == "PNG")
        #expect(uppercaseExtInfo.color == Color.teal)
        #expect(uppercaseExtInfo.pictogramName == "photo.fill")

        let trailingPunctuationInfo = MediaItemFormatStyle.formatInfo(for: trailingPunctuationItem)
        #expect(trailingPunctuationInfo.label == "PHOTO")
        #expect(trailingPunctuationInfo.color == Color(white: 0.30))
        #expect(trailingPunctuationInfo.pictogramName == "photo.fill")

        let videoInfo = MediaItemFormatStyle.formatInfo(for: videoItem)
        #expect(videoInfo.label == "MP4")
        #expect(videoInfo.color == Color.blue)
        #expect(videoInfo.pictogramName == "play.fill")
    }
}
#endif
