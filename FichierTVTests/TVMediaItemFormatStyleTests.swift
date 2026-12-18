//
//  TVMediaItemFormatStyleTests.swift
//  FichierTVTests
//

#if DEBUG
import Testing
import SwiftUI
@testable import FichierTV
import FichierKit

@Suite("TVMediaItemFormatStyle Tests")
@MainActor
struct TVMediaItemFormatStyleTests {

    @Test("Labels resolve for PDF, GIF, video, image, and folders")
    func labels() {
        let pdfItem = MediaSourceItem(id: "1", name: "document.pdf", path: "document.pdf", type: .image)
        let gifItem = MediaSourceItem(id: "2", name: "animation.gif", path: "animation.gif", type: .image)
        let mp4Item = MediaSourceItem(id: "3", name: "clip.mp4", path: "clip.mp4", type: .video)
        let mkvItem = MediaSourceItem(id: "4", name: "movie.mkv", path: "movie.mkv", type: .video)
        let pngItem = MediaSourceItem(id: "5", name: "photo.png", path: "photo.png", type: .image)
        let jpgItem = MediaSourceItem(id: "6", name: "photo.jpg", path: "photo.jpg", type: .image)
        let unnamedVideo = MediaSourceItem(id: "7", name: "unknown", path: "unknown", type: .video)
        let unnamedImage = MediaSourceItem(id: "8", name: "unknown", path: "unknown", type: .image)
        let folderWithCount = MediaSourceItem(id: "9", name: "Vacation", path: "Vacation", type: .folder, size: 42)
        let emptyFolder = MediaSourceItem(id: "10", name: "Empty", path: "Empty", type: .folder, size: 0)

        #expect(TVMediaItemFormatStyle.label(for: pdfItem) == "PDF")
        #expect(TVMediaItemFormatStyle.label(for: gifItem) == "GIF")
        #expect(TVMediaItemFormatStyle.label(for: mp4Item) == "MP4")
        #expect(TVMediaItemFormatStyle.label(for: mkvItem) == "MKV")
        #expect(TVMediaItemFormatStyle.label(for: pngItem) == "PNG")
        #expect(TVMediaItemFormatStyle.label(for: jpgItem) == "JPG")
        #expect(TVMediaItemFormatStyle.label(for: unnamedVideo) == "VIDEO")
        #expect(TVMediaItemFormatStyle.label(for: unnamedImage) == "PHOTO")
        #expect(TVMediaItemFormatStyle.label(for: folderWithCount) == "42")
        #expect(TVMediaItemFormatStyle.label(for: emptyFolder) == "FOLDER")
    }

    @Test("Colors resolve by media format")
    func colors() {
        let pdfItem = MediaSourceItem(id: "1", name: "document.pdf", path: "document.pdf", type: .image)
        let gifItem = MediaSourceItem(id: "2", name: "animation.gif", path: "animation.gif", type: .image)
        let mp4Item = MediaSourceItem(id: "3", name: "clip.mp4", path: "clip.mp4", type: .video)
        let mkvItem = MediaSourceItem(id: "4", name: "movie.mkv", path: "movie.mkv", type: .video)
        let pngItem = MediaSourceItem(id: "5", name: "photo.png", path: "photo.png", type: .image)
        let jpgItem = MediaSourceItem(id: "6", name: "photo.jpg", path: "photo.jpg", type: .image)
        let heicItem = MediaSourceItem(id: "7", name: "photo.heic", path: "photo.heic", type: .image)
        let webpItem = MediaSourceItem(id: "8", name: "photo.webp", path: "photo.webp", type: .image)
        let dngItem = MediaSourceItem(id: "9", name: "photo.dng", path: "photo.dng", type: .image)
        let folderItem = MediaSourceItem(id: "10", name: "docs", path: "docs", type: .folder)

        #expect(TVMediaItemFormatStyle.color(for: pdfItem) == Color(red: 0.90, green: 0.25, blue: 0.25))
        #expect(TVMediaItemFormatStyle.color(for: gifItem) == Color.orange)
        #expect(TVMediaItemFormatStyle.color(for: mp4Item) == Color.blue)
        #expect(TVMediaItemFormatStyle.color(for: mkvItem) == Color(red: 0.58, green: 0.28, blue: 0.88))
        #expect(TVMediaItemFormatStyle.color(for: pngItem) == Color.teal)
        #expect(TVMediaItemFormatStyle.color(for: jpgItem) == Color.green)
        #expect(TVMediaItemFormatStyle.color(for: heicItem) == Color.cyan)
        #expect(TVMediaItemFormatStyle.color(for: webpItem) == Color.blue)
        #expect(TVMediaItemFormatStyle.color(for: dngItem) == Color(red: 0.58, green: 0.28, blue: 0.88))
        #expect(TVMediaItemFormatStyle.color(for: folderItem) == Color(white: 0.35))
    }

    @Test("Pictogram SF Symbol names resolve by media type")
    func pictograms() {
        let videoItem = MediaSourceItem(id: "1", name: "clip.mp4", path: "clip.mp4", type: .video)
        let photoItem = MediaSourceItem(id: "2", name: "photo.jpg", path: "photo.jpg", type: .image)
        let folderItem = MediaSourceItem(id: "3", name: "Vacation", path: "Vacation", type: .folder)

        #expect(TVMediaItemFormatStyle.pictogramName(for: videoItem) == "play.fill")
        #expect(TVMediaItemFormatStyle.pictogramName(for: photoItem) == "photo.fill")
        #expect(TVMediaItemFormatStyle.pictogramName(for: folderItem) == "folder.fill")
    }

    @Test("formatInfo resolves tuple across edge cases")
    func formatInfo() {
        let pdfItem = MediaSourceItem(id: "1", name: "document.pdf", path: "document.pdf", type: .image)
        let gifItem = MediaSourceItem(id: "2", name: "animation.gif", path: "animation.gif", type: .image)
        let emptyExtItem = MediaSourceItem(id: "3", name: "unknown", path: "unknown", type: .image)
        let uppercaseExtItem = MediaSourceItem(id: "4", name: "PHOTO.PNG", path: "PHOTO.PNG", type: .image)
        let trailingPunctuationItem = MediaSourceItem(id: "5", name: "file.jpg..", path: "file.jpg..", type: .image)
        let folderWithSize = MediaSourceItem(id: "6", name: "Vacation", path: "Vacation", type: .folder, size: 42)
        let emptyFolder = MediaSourceItem(id: "7", name: "Empty", path: "Empty", type: .folder, size: 0)
        let videoItem = MediaSourceItem(id: "8", name: "clip.mp4", path: "clip.mp4", type: .video)

        let pdfInfo = TVMediaItemFormatStyle.formatInfo(for: pdfItem)
        #expect(pdfInfo.label == "PDF")
        #expect(pdfInfo.color == Color(red: 0.90, green: 0.25, blue: 0.25))
        #expect(pdfInfo.pictogramName == "photo.fill")

        let gifInfo = TVMediaItemFormatStyle.formatInfo(for: gifItem)
        #expect(gifInfo.label == "GIF")
        #expect(gifInfo.color == Color.orange)
        #expect(gifInfo.pictogramName == "photo.fill")

        let emptyExtInfo = TVMediaItemFormatStyle.formatInfo(for: emptyExtItem)
        #expect(emptyExtInfo.label == "PHOTO")
        #expect(emptyExtInfo.color == Color(white: 0.30))
        #expect(emptyExtInfo.pictogramName == "photo.fill")

        let uppercaseExtInfo = TVMediaItemFormatStyle.formatInfo(for: uppercaseExtItem)
        #expect(uppercaseExtInfo.label == "PNG")
        #expect(uppercaseExtInfo.color == Color.teal)
        #expect(uppercaseExtInfo.pictogramName == "photo.fill")

        let trailingPunctuationInfo = TVMediaItemFormatStyle.formatInfo(for: trailingPunctuationItem)
        #expect(trailingPunctuationInfo.label == "PHOTO")
        #expect(trailingPunctuationInfo.color == Color(white: 0.30))
        #expect(trailingPunctuationInfo.pictogramName == "photo.fill")

        let folderWithSizeInfo = TVMediaItemFormatStyle.formatInfo(for: folderWithSize)
        #expect(folderWithSizeInfo.label == "42")
        #expect(folderWithSizeInfo.color == Color(white: 0.35))
        #expect(folderWithSizeInfo.pictogramName == "folder.fill")

        let emptyFolderInfo = TVMediaItemFormatStyle.formatInfo(for: emptyFolder)
        #expect(emptyFolderInfo.label == "FOLDER")
        #expect(emptyFolderInfo.color == Color(white: 0.35))
        #expect(emptyFolderInfo.pictogramName == "folder.fill")

        let videoInfo = TVMediaItemFormatStyle.formatInfo(for: videoItem)
        #expect(videoInfo.label == "MP4")
        #expect(videoInfo.color == Color.blue)
        #expect(videoInfo.pictogramName == "play.fill")
    }
}
#endif
