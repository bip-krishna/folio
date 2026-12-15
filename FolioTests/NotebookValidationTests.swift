import Foundation
import Testing
@testable import Folio

struct NotebookValidationTests {
    @MainActor
    @Test func invalidLocalPageIsIsolatedWithItsOriginalFileIntact() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = Library(directory: folder)
        let good = try #require(library.create(title: "Good", cover: .fern, stock: .plain))
        let page = Leaf()
        let bad = Book(title: "Duplicate page", cover: .clay, pages: [page, page])
        let file = folder.appending(path: bad.id.uuidString + ".json")
        let data = try JSONEncoder().encode(bad)
        try data.write(to: file)
        let reopened = Library(directory: folder)
        #expect(reopened.books.map(\.id) == [good])
        #expect(reopened.problem?.contains(file.lastPathComponent) == true)
        #expect(try Data(contentsOf: file) == data)
    }

    @Test func syncedPagesCanShareStrokeIDsButNotAnInvalidGraphRange() async throws {
        let stroke = Mark(points: [CGPoint(x: 580, y: 60), CGPoint(x: 650, y: 60)],
                          pigment: .cobalt, width: 2, highlighted: false)
        let pages = stroke.canvasParts().map { Leaf(ink: [$1], canvasTile: $0) }
        var book = Book(title: "Crossing", cover: .indigo, pages: pages)
        let bytes = try DriveNotebookDocument(book).encode()
        let loaded = try await DriveNotebookDocument.read(bytes, expected: book.id)
        #expect(loaded.pages.count == 2)
        #expect(loaded.pages.allSatisfy { $0.ink?.first?.id == stroke.id })

        let row = try #require(MathInkRow.selection([stroke]))
        var link = LiveMathLink(row: row, expression: "y=x")
        link.plotLimit = -1
        book.pages[0].saveLink(link)
        let invalid = try DriveNotebookDocument(book).encode()
        await #expect(throws: DriveNotebookIssue.invalid) {
            try await DriveNotebookDocument.read(invalid, expected: book.id)
        }
    }
}
