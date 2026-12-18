//
//  PDFKitCoordinatorTests.swift
//  fichier
//

#if DEBUG
import Testing
import PDFKit
import UIKit
@testable import Fichier

@Suite("PDFKitCoordinator Tests")
@MainActor
struct PDFKitCoordinatorTests {

    @Test("Coordinator initialization and single tap callback")
    func coordinatorInitialization() {
        var pageChangedCalled = false
        var tapCalled = false

        let coordinator = PDFKitCoordinator(
            onPageChange: { _, _ in pageChangedCalled = true },
            onTap: { tapCalled = true }
        )

        coordinator.handleSingleTap()
        #expect(tapCalled)
        #expect(!pageChangedCalled)
    }

    @Test("Attach to PDFView updates page info and detach clears reference")
    func attachAndPageChange() {
        var currentPage = 0
        var totalPages = 0

        let coordinator = PDFKitCoordinator(
            onPageChange: { current, total in
                currentPage = current
                totalPages = total
            }
        )

        let pdfView = PDFView()
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200))
        let data = renderer.pdfData { context in
            context.beginPage()
            context.beginPage()
        }
        pdfView.document = PDFDocument(data: data)

        coordinator.attach(to: pdfView)
        coordinator.updatePageInfo()

        #expect(totalPages == 2)
        #expect(currentPage == 1)

        coordinator.detach()
        #expect(coordinator.pdfView == nil)
    }

    @Test("Page range change callback reports valid range")
    func pageRangeChangeCallback() {
        var rangeFirst = 0
        var rangeLast = 0
        var rangeTotal = 0

        let coordinator = PDFKitCoordinator(
            onPageRangeChange: { first, last, total in
                rangeFirst = first
                rangeLast = last
                rangeTotal = total
            }
        )

        let pdfView = PDFView()
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200))
        let data = renderer.pdfData { context in
            context.beginPage()
            context.beginPage()
            context.beginPage()
        }
        pdfView.document = PDFDocument(data: data)

        coordinator.attach(to: pdfView)
        coordinator.updatePageInfo()

        #expect(rangeTotal == 3)
        #expect(rangeFirst >= 1)
        #expect(rangeLast >= rangeFirst)

        coordinator.detach()
    }

    @Test("Navigation methods execute safely")
    func navigationMethods() {
        let coordinator = PDFKitCoordinator(isBookMode: true)
        let pdfView = PDFView()
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200))
        let data = renderer.pdfData { context in
            context.beginPage()
            context.beginPage()
            context.beginPage()
        }
        pdfView.document = PDFDocument(data: data)
        coordinator.attach(to: pdfView)

        coordinator.goToPage(index: 1)
        #expect(coordinator.pdfView != nil)

        coordinator.goToNext()
        coordinator.goToPrevious()
        coordinator.updateScrollState()

        let pan = UIPanGestureRecognizer()
        coordinator.handlePanGesture(pan)

        coordinator.detach()
    }
}
#endif
