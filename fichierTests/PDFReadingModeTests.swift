//
//  PDFReadingModeTests.swift
//  fichier
//

#if DEBUG
import Testing
@testable import Fichier

@Suite("PDFReadingMode Tests")
struct PDFReadingModeTests {

    @Test("All cases count is 3")
    func allCasesCount() {
        #expect(PDFReadingMode.allCases.count == 3)
    }

    @Test("Continuous reading mode properties")
    func continuousReadingMode() {
        let mode = PDFReadingMode.continuous
        #expect(!mode.isBookMode)
        #expect(!mode.displaysAsBook)
        #expect(mode.rawValue == "continuous")
        #expect(mode.id == "continuous")
        #expect(mode.iconName == "doc.text")
    }

    @Test("Book reading mode properties")
    func bookReadingMode() {
        let mode = PDFReadingMode.book
        #expect(mode.isBookMode)
        #expect(mode.displaysAsBook)
        #expect(mode.rawValue == "book")
        #expect(mode.id == "book")
        #expect(mode.iconName == "book")
    }

    @Test("Two-up reading mode properties")
    func twoUpReadingMode() {
        let mode = PDFReadingMode.twoUp
        #expect(mode.isBookMode)
        #expect(!mode.displaysAsBook)
        #expect(mode.rawValue == "twoUp")
        #expect(mode.id == "twoUp")
        #expect(mode.iconName == "rectangle.split.2x1")
    }
}
#endif
