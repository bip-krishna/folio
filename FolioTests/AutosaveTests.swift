import Foundation
import Testing
@testable import Folio

@MainActor
struct AutosaveTests {
    @Test func newestSnapshotWinsAndImmediateChangesSupersedePendingWrites() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = Library(directory: directory)
        func edit(_ title: String) throws -> UUID {
            let id = try #require(library.create(title: title, cover: .fern, stock: .grid))
            var book = try #require(library.books.first)
            for i in 1...12 {
                book.pages[0].text = "Line \(i)"
                library.update(book)
            }
            return id
        }
        let saved = try edit("Debounced")
        let renamed = try edit("Before")
        library.rename(renamed, to: "After")
        let deleted = try edit("Deleted")
        library.delete(deleted)

        // Wait for the one outstanding save before reading from a new library.
        let deadline = ContinuousClock.now + .seconds(5)
        var disk: Library
        repeat {
            try await Task.sleep(for: .milliseconds(100))
            disk = Library(directory: directory)
        } while disk.books.first(where: { $0.id == saved })?.pages[0].text != "Line 12" && ContinuousClock.now < deadline

        #expect(disk.books.count == 2)
        #expect(disk.books.first(where: { $0.id == saved })?.pages[0].text == "Line 12")
        #expect(disk.books.first(where: { $0.id == renamed })?.title == "After")
        #expect(disk.books.first(where: { $0.id == renamed })?.pages[0].text == "Line 12")
        #expect(!disk.books.contains(where: { $0.id == deleted }))
    }

    @Test func pressureAndBatchedHitTestsKeepEdgesAndRejectDistantStrokes() {
        let mark = Mark(points: [.zero, CGPoint(x: 100, y: 0)], pigment: .ocean, width: 10,
                        highlighted: false, pressures: [1, 1])
        #expect(mark.hits(any: [CGPoint(x: -300, y: 40), CGPoint(x: 48, y: 7)], tolerance: 0))
        #expect(!mark.hits(CGPoint(x: 50, y: 8), tolerance: 0))
    }
}
