//
//  PDFPlaylistNavigationTests.swift
//  fichier
//

#if !os(tvOS) && DEBUG
import Testing
@testable import Fichier

@Suite("PDFPlaylistNavigation Tests")
@MainActor
struct PDFPlaylistNavigationTests {

    private func createTestMediaItem(name: String) -> MediaItem {
        MediaItem(
            locationID: "loc_pdf_test",
            name: name,
            rootName: "documents",
            path: "documents/\(name)",
            isDirectory: false
        )
    }

    @Test("Single document playlist initializes with one PDF")
    func singleDocumentPlaylistInitialization() {
        let manager = StorageLocationManager()
        let doc1 = createTestMediaItem(name: "doc1.pdf")

        let viewModel = PDFDetailViewModel(
            manager: manager,
            documents: [doc1],
            initialItem: doc1
        )

        #expect(viewModel.documents.count == 1)
        #expect(viewModel.documents.first?.id == doc1.id)
    }

    @Test("Multiple documents playlist filters PDFs only")
    func multipleDocumentsPlaylistFiltersPDFsOnly() {
        let manager = StorageLocationManager()
        let doc1 = createTestMediaItem(name: "report.pdf")
        let image = createTestMediaItem(name: "photo.jpg")
        let doc2 = createTestMediaItem(name: "guide.pdf")

        let viewModel = PDFDetailViewModel(
            manager: manager,
            documents: [doc1, image, doc2],
            initialItem: doc1
        )

        #expect(viewModel.documents.count == 2)
        #expect(viewModel.documents.map(\.name) == ["report.pdf", "guide.pdf"])
    }

    @Test("Filtered context containing target PDF resolves filtered sublist")
    func contextContainsTargetPDFResolvesFilteredSublist() {
        let doc1 = createTestMediaItem(name: "invoice_2025.pdf")
        let doc2 = createTestMediaItem(name: "invoice_2026.pdf")
        let doc3 = createTestMediaItem(name: "guide.pdf")
        let folderPictures = [doc1, doc2, doc3]

        let filteredContext = [doc1, doc2]

        let source = filteredContext.contains(where: { $0.id == doc1.id }) ? filteredContext : folderPictures
        let manager = StorageLocationManager()
        let viewModel = PDFDetailViewModel(manager: manager, documents: source, initialItem: doc1)
        #expect(viewModel.documents.count == 2)
        #expect(viewModel.documents.map(\.name) == ["invoice_2025.pdf", "invoice_2026.pdf"])
    }

    @Test("Empty or stale context falls back to all folder PDFs")
    func contextEmptyOrMissingTargetPDFResolvesAllFolderPDFs() {
        let doc1 = createTestMediaItem(name: "file1.pdf")
        let doc2 = createTestMediaItem(name: "file2.pdf")
        let doc3 = createTestMediaItem(name: "file3.pdf")
        let photo = createTestMediaItem(name: "image.png")
        let folderPictures = [doc1, doc2, doc3, photo]

        let emptyContext: [MediaItem] = []

        let source = emptyContext.contains(where: { $0.id == doc1.id }) ? emptyContext : folderPictures
        let manager = StorageLocationManager()
        let viewModel = PDFDetailViewModel(manager: manager, documents: source, initialItem: doc1)
        #expect(viewModel.documents.count == 3)
        #expect(viewModel.documents.map(\.name) == ["file1.pdf", "file2.pdf", "file3.pdf"])
    }
}
#endif
