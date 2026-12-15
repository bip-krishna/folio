import Foundation
import Testing
@testable import Folio

struct MagicGeometryTests {
    private func mark(_ pairs: [(CGFloat, CGFloat)]) -> Mark {
        Mark(points: pairs.map { CGPoint(x: $0.0, y: $0.1) }, pigment: .teal, width: 2.5, highlighted: false)
    }

    private var grid: [Mark] {
        [mark([(35, 40), (130, 43), (231, 44)]), mark([(41, 115), (232, 111)]),
         mark([(45, 186), (235, 188)]), mark([(39, 38), (43, 185)]),
         mark([(96, 40), (101, 182)]), mark([(233, 42), (229, 186)])]
    }

    @Test func straightensTheGridAndKeepsContentsAndLineStyles() throws {
        let handwriting = mark([(115, 89), (125, 58), (137, 87)])
        let underline = mark([(122, 96), (170, 98)])
        let originals = grid
        let fit = try #require(MagicCorrection.fit(originals + [handwriting, underline]))
        #expect(fit.kind == .table(rows: 2, columns: 2))
        #expect(fit.ids == Set(originals.map(\.id)))
        #expect(fit.strokes.allSatisfy { $0.pigment == .teal && $0.width == 2.5 && $0.pencilDrawing == nil })
        #expect(fit.strokes[0].points == [CGPoint(x: 41, y: 42), CGPoint(x: 231, y: 42)])
        #expect(fit.strokes[4].points == [CGPoint(x: 98.5, y: 42), CGPoint(x: 98.5, y: 187)])
        #expect(try JSONDecoder().decode([Mark].self, from: JSONEncoder().encode(fit.strokes))[4].points == fit.strokes[4].points)
    }

    @Test func singlePerimeterAndDividersGiveEditableCells() throws {
        let box = mark([(42, 39), (231, 42), (229, 185), (40, 187), (43, 42)])
        #expect(MagicCorrection.fit([box])?.kind == .rectangle)
        let fit = try #require(MagicCorrection.fit([box, grid[1], grid[4]]))
        #expect(fit.kind == .table(rows: 2, columns: 2))
        #expect(fit.strokes.count == 3)
        #expect(fit.strokes[0].points.first == fit.strokes[0].points.last)
    }

    @Test func keepsHandwrittenBoxesHighlightsAndLayerOrderInsideTheGrid() throws {
        let box = mark([(108, 61), (136, 61), (136, 85), (108, 85), (108, 61)])
        var highlight = mark([(40, 65), (210, 63)])
        highlight.highlighted = true
        let lines = grid
        let original = Leaf(ink: [lines[0], box, highlight] + lines.dropFirst())
        let selection = MagicSelection(trace: [CGPoint(x: 10, y: 20), CGPoint(x: 253, y: 206)],
                                       sheets: [(original, .zero)], tapRadius: 6)
        let fit = try #require(MagicCorrection.fit(selection.marks))
        #expect(fit.kind == .table(rows: 2, columns: 2))
        let edited = fit.applying(to: original)
        #expect(edited.ink?.map(\.id) == original.ink?.map(\.id))
        #expect(edited.ink?[0].points != original.ink?[0].points)
        #expect(edited.ink?[1].points == box.points)
        #expect(edited.ink?[2].points == highlight.points)
        #expect(edited.ink?[2].highlighted == true)
        #expect(original.ink?.first?.points == lines[0].points)
    }

    @Test func fitsShapesAndRejectsFreehandScribbles() {
        for radius: CGFloat in [40, 85] {
            let ellipse = mark((0...80).map { i in
                let t = CGFloat(i) * .pi / 40 + 0.03
                return (120 + radius * cos(t), 100 + 40 * sin(t))
            })
            #expect(MagicCorrection.fit([ellipse])?.kind == (radius == 40 ? .circle : .oval))
        }
        #expect(MagicCorrection.fit([mark([(30, 180), (90, 50), (150, 181), (30, 180)])])?.kind == .triangle)
        #expect(MagicCorrection.fit([mark([(30, 102), (90, 100), (160, 97)])])?.kind == .line)
        #expect(MagicCorrection.fit([mark([(5, 4), (15, 80), (88, 5), (92, 60)])]) == nil)
        #expect(MagicCorrection.fit([mark([(1, 2)])]) == nil)
        #expect(MagicCorrection.fit([]) == nil)
    }

    @Test func onlyPicksWholeStrokesAndProtectsLiveMath() throws {
        let content = grid
        let crossing = mark([(65, 78), (420, 78)])
        var highlight = mark([(44, 98), (72, 98)])
        highlight.highlighted = true
        let source = mark([(105, 86), (120, 81)])
        let answer = mark([(125, 84), (145, 82)])
        var link = LiveMathLink(row: try #require(MathInkRow.selection([source])), expression: "3+4=")
        link.answer = .init([answer])
        var leaf = Leaf(ink: content + [crossing, highlight, source, answer], mathLinks: [link])
        leaf.setText(PageText(origin: CGPoint(x: 54, y: 60), text: "Topic"))
        leaf.setText(PageText(origin: CGPoint(x: 354, y: 60), text: "Outside"))
        leaf.setText(PageText(origin: CGPoint(x: 203, y: 100), text: "Partly selected"))
        let loop = (0...60).map { i in
            let angle = CGFloat(i) * .pi / 30
            return CGPoint(x: 132 + 155 * cos(angle), y: 110 + 146 * sin(angle))
        }
        let selected = MagicSelection(trace: loop, sheets: [(leaf, .zero)], tapRadius: 5)
        #expect(selected.marks.map(\.id) == content.map(\.id))
        #expect(selected.labels == ["Topic"])
        let tap = MagicSelection(trace: [CGPoint(x: 94, y: 42)], sheets: [(leaf, .zero)], tapRadius: 7)
        #expect(tap.marks.count == 1)
        let label = MagicSelection(trace: [CGPoint(x: 58, y: 64)], sheets: [(leaf, .zero)], tapRadius: 5)
        #expect(label.labels == ["Topic"])
        #expect(!label.labelBounds.isNull)
        let miss = MagicSelection(trace: [CGPoint(x: 410, y: 510)], sheets: [(leaf, .zero)], tapRadius: 5)
        #expect(miss.isEmpty)
    }

    @Test func crossingTheCanvasSeamProducesOneSelectionAndNoDuplicateIDs() throws {
        let originals = grid.map { $0.translated(by: CGSize(width: 500, height: 0)) }
        let byTile = Dictionary(grouping: originals.flatMap { $0.canvasParts() }, by: \.0)
        let sheets = byTile.map { (Leaf(ink: $1.map(\.1), canvasTile: $0), $0.paperOrigin) }
        let pick = MagicSelection(trace: [CGPoint(x: 512, y: 20), CGPoint(x: 760, y: 200)], sheets: sheets, tapRadius: 6)
        #expect(pick.marks.count == 6)
        let fit = try #require(MagicCorrection.fit(pick.marks))
        #expect(fit.kind == .table(rows: 2, columns: 2))
        let pieces = Dictionary(grouping: fit.strokes.flatMap { $0.canvasParts() }, by: \.0)
        for (leaf, origin) in sheets {
            let tile = CanvasTile.containingPaperPoint(origin)
            let edited = fit.applying(to: leaf, pieces: (pieces[tile] ?? []).map(\.1))
            let ink = try #require(edited.ink)
            #expect(Set(ink.map(\.id)).count == ink.count)
            let border = try #require(ink.first(where: { $0.id == originals[0].id }))
            #expect(border.translated(by: CGSize(width: origin.x, height: origin.y)).points == fit.strokes[0].points)
        }
    }
}
