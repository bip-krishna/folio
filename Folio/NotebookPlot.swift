import Foundation

/// A gesture keeps its starting graph, even if PencilKit commits another stroke meanwhile.
struct NotebookPlot {
    let pageID: UUID
    let linkID: UUID
    let revision: UUID
    let range: Double
    let center: CGPoint
    let bounds: CGRect
    private let inputOffset: CGSize
    private let function: MathFunction
    private let original: [Mark]
    private let pageSize: CGSize
    private let dark: Bool

    init?(_ link: LiveMathLink, on page: Leaf, inputOffset: CGSize = .zero) {
        guard link.state == .current, let output = link.graph, !output.ids.isEmpty,
              PlotScale.bounds.contains(link.plotLimit), Leaf.plotSide(on: page.size) >= 80,
              let function = PageMath(link.expression)?.graph else { return nil }
        let marks = (page.ink ?? []).filter { output.ids.contains($0.id) }
        guard marks.count == output.ids.count else { return nil }
        pageID = page.id
        linkID = link.id
        revision = link.revision
        range = link.plotLimit
        center = link.plotCenter ?? .zero
        bounds = output.bounds
        self.inputOffset = inputOffset
        original = marks
        self.function = function
        pageSize = page.size
        dark = page.stock == .midnight && page.pdfPage == nil
    }

    var viewport: PlotViewport { PlotViewport(limit: range, center: center) }

    /// Match the graph inspector's coordinates. The touch surface can start
    /// between tiles, and the paper square may already have moved in this drag.
    func pinchAnchor(at point: CGPoint, translation: CGSize, scale: CGFloat) -> CGPoint {
        let origin = Self.origin(for: bounds.size, at: CGPoint(x: bounds.minX + translation.width,
                                                               y: bounds.minY + translation.height), on: pageSize)
        let radius = Leaf.plotSide(on: pageSize) / 2 - MathPlot.paperInset
        let x = point.x - inputOffset.width - origin.x - bounds.width / 2
        let y = origin.y + bounds.height / 2 + inputOffset.height - point.y
        // Touch and layout coordinates round independently. Suppress only
        // sub-point noise at the center so repeated centered pinches stay put.
        if max(abs(x), abs(y)) * scale < 0.5 { return .zero }
        return CGPoint(x: min(1, max(-1, x / radius)), y: min(1, max(-1, y / radius)))
    }

    func transform(translation: CGSize, magnification: CGFloat) -> PlotChange {
        let limit = PlotScale.bounded(range / max(0.001, magnification))
        return change(translation: translation, limit: limit, center: center)
    }

    func change(translation: CGSize, limit: Double, center: CGPoint) -> PlotChange {
        let strokes = limit == range && center == self.center ? original : MathPlot(function: function, limit: limit, center: center)
            .strokes(side: Leaf.plotSide(on: pageSize), dark: dark)
        let target = CGPoint(x: bounds.minX + translation.width, y: bounds.minY + translation.height)
        let placed = Self.place(strokes, at: target, on: pageSize)
        return PlotChange(pageID: pageID, linkID: linkID, revision: revision, range: limit, center: center, strokes: placed)
    }

    static func place(_ strokes: [Mark], at target: CGPoint, on page: CGSize) -> [Mark] {
        let bounds = MathInkRow.bounds(of: strokes)
        guard !bounds.isNull else { return [] }
        let position = origin(for: bounds.size, at: target, on: page)
        let offset = CGSize(width: position.x - bounds.minX, height: position.y - bounds.minY)
        return offset == .zero ? strokes : strokes.map { $0.translated(by: offset) }
    }

    private static func origin(for size: CGSize, at target: CGPoint, on page: CGSize) -> CGPoint {
        CGPoint(x: max(4, min(target.x, page.width - size.width - 4)),
                y: max(4, min(target.y, page.height - size.height - 4)))
    }
}

struct PlotChange {
    let pageID: UUID
    let linkID: UUID
    let revision: UUID
    let range: Double
    let center: CGPoint
    let strokes: [Mark]

    func apply(to page: inout Leaf) -> Bool {
        guard page.id == pageID, var link = page.mathLinks?.first(where: { $0.id == linkID }),
              link.state == .current, link.revision == revision, let old = link.graph,
              var ink = page.ink, let start = ink.firstIndex(where: { old.ids.contains($0.id) })
        else { return false }
        // Keep annotations above the graph, including ones added while it was moving.
        ink.removeAll { old.ids.contains($0.id) }
        ink.insert(contentsOf: strokes, at: start)
        page.ink = ink
        link.graph = .init(strokes)
        link.plotLimit = range
        link.plotCenter = center == .zero ? nil : center
        link.revision = UUID()
        page.saveLink(link)
        return true
    }
}
