import Foundation
import Testing
@testable import Folio

struct CanvasContinuityTests {
    @Test func panningKeepsOnlyVisibleDraftsAndActiveTyping() throws {
        var window = CanvasWindow()
        window.maximum = CanvasTile(column: 2, row: 0)
        var drafts = window.drafts(reusing: [], occupied: [.origin], typingOn: nil, stock: .midnight)
        #expect(drafts.count == 2)
        #expect(drafts.allSatisfy { $0.stock == .midnight })
        let caret = try #require(drafts.first?.id)
        for x in 1...500 {
            let neighbor = drafts.last?.id
            window.minimum.column = x
            window.maximum.column = x + 2
            drafts = window.drafts(reusing: drafts, occupied: [.origin], typingOn: caret, stock: .midnight)
            #expect(drafts.count <= 4)
            #expect(drafts.contains { $0.id == neighbor })
        }
        #expect(drafts.contains { $0.id == caret })
        drafts = window.drafts(reusing: drafts, occupied: [window.minimum], typingOn: nil, stock: .midnight)
        #expect(drafts.count == 2)
        #expect(!drafts.contains { $0.id == caret })
    }

    @Test func diagonalCrossingSkipsTheUntouchedCorner() {
        let mark = Mark(points: [CGPoint(x: 530, y: 650), CGPoint(x: 790, y: 880)],
                        pigment: .ocean, width: 2, highlighted: false)
        let parts = mark.canvasParts()
        #expect(parts.map(\.0) == [.origin, CanvasTile(column: 1, row: 0), CanvasTile(column: 1, row: 1)])
        for (tile, part) in parts {
            let corner = tile.paperOrigin
            #expect(part.id == mark.id)
            #expect(part.translated(by: CGSize(width: corner.x, height: corner.y)).points == mark.points)
        }
    }

    @Test func verticalStrokeTouchesBothSidesOfNegativeSeam() {
        let mark = Mark(points: [CGPoint(x: -20, y: -900), CGPoint(x: -20, y: -750)],
                        pigment: .ocean, width: 2, highlighted: false)
        #expect(mark.canvasParts().map(\.0) == [CanvasTile(column: -1, row: -2), CanvasTile(column: -1, row: -1)])
    }
}
