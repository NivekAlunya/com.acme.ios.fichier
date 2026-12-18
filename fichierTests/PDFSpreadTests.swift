//
//  PDFSpreadTests.swift
//  fichier
//

#if DEBUG
import Testing
@testable import Fichier

@Suite("PDFSpread Tests")
struct PDFSpreadTests {

    @Test("Build spreads with cover page")
    func buildSpreadsWithCover() {
        let spreads = PDFSpread.buildSpreads(pageCount: 5, displaysAsBook: true)
        #expect(spreads.count == 3)
        #expect(spreads[0].pageIndices == [0])
        #expect(spreads[0].firstPageNumber == 1)
        #expect(spreads[0].lastPageNumber == 1)
        #expect(spreads[0].displayText == "Page 1")

        #expect(spreads[1].pageIndices == [1, 2])
        #expect(spreads[1].firstPageNumber == 2)
        #expect(spreads[1].lastPageNumber == 3)
        #expect(spreads[1].displayText == "Pages 2–3")

        #expect(spreads[2].pageIndices == [3, 4])
        #expect(spreads[2].firstPageNumber == 4)
        #expect(spreads[2].lastPageNumber == 5)
    }

    @Test("Build spreads without cover page")
    func buildSpreadsWithoutCover() {
        let spreads = PDFSpread.buildSpreads(pageCount: 3, displaysAsBook: false)
        #expect(spreads.count == 2)
        #expect(spreads[0].pageIndices == [0, 1])
        #expect(spreads[1].pageIndices == [2])
        #expect(spreads[1].displayText == "Page 3")
    }

    @Test("Build spreads for single page")
    func buildSpreadsSinglePage() {
        let spreads = PDFSpread.buildSpreads(pageCount: 1, displaysAsBook: true)
        #expect(spreads.count == 1)
        #expect(spreads[0].pageIndices == [0])
        #expect(spreads[0].displayText == "Page 1")
    }

    @Test("Build spreads for zero pages returns empty")
    func buildSpreadsEmpty() {
        let spreads = PDFSpread.buildSpreads(pageCount: 0, displaysAsBook: true)
        #expect(spreads.isEmpty)
    }
}
#endif
