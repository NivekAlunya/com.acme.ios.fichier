//
//  FolderCoverImageMatcherTests.swift
//  fichierTests
//
//

#if DEBUG && canImport(XCTest)
import XCTest
import FichierKit
@testable import Fichier

final class FolderCoverImageMatcherTests: XCTestCase {
    func testExactAudioStemMatchTakesHighestPriority() {
        let candidates = [
            MediaSourceItem(id: "1", name: "cover.jpg", path: "Album/cover.jpg", type: .image),
            MediaSourceItem(id: "2", name: "Track 01.png", path: "Album/Track 01.png", type: .image),
            MediaSourceItem(id: "3", name: "zzz.jpg", path: "Album/zzz.jpg", type: .image)
        ]

        let selected = FolderCoverImageMatcher.selectCoverItem(
            forAudioFileName: "Track 01.flac",
            from: candidates
        )
        XCTAssertEqual(selected?.id, "2")
    }

    func testPreferredCoverNamesMatchInPriorityOrder() {
        let candidates = [
            MediaSourceItem(id: "1", name: "folder.png", path: "Album/folder.png", type: .image),
            MediaSourceItem(id: "2", name: "cover.jpg", path: "Album/cover.jpg", type: .image),
            MediaSourceItem(id: "3", name: "aaa.jpg", path: "Album/aaa.jpg", type: .image)
        ]

        let selected = FolderCoverImageMatcher.selectCoverItem(
            forAudioFileName: "01 - Intro.mp3",
            from: candidates
        )
        XCTAssertEqual(selected?.id, "2")
    }

    func testFallsBackToFirstAlphabeticalImageWhenNoPreferredNameExists() {
        let candidates = [
            MediaSourceItem(id: "1", name: "scan_02.jpg", path: "Album/scan_02.jpg", type: .image),
            MediaSourceItem(id: "2", name: "scan_01.png", path: "Album/scan_01.png", type: .image),
            MediaSourceItem(id: "3", name: "01 - Intro.mp3", path: "Album/01 - Intro.mp3", type: .audio)
        ]

        let selected = FolderCoverImageMatcher.selectCoverItem(
            forAudioFileName: "01 - Intro.mp3",
            from: candidates
        )
        XCTAssertEqual(selected?.id, "2")
    }

    func testReturnsNilWhenFolderContainsNoImages() {
        let candidates = [
            MediaSourceItem(id: "1", name: "01 - Intro.mp3", path: "Album/01 - Intro.mp3", type: .audio),
            MediaSourceItem(id: "2", name: "notes.pdf", path: "Album/notes.pdf", type: .document)
        ]

        let selected = FolderCoverImageMatcher.selectCoverItem(
            forAudioFileName: "01 - Intro.mp3",
            from: candidates
        )
        XCTAssertNil(selected)
    }
}
#endif
