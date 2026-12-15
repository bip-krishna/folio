import Foundation
import CoreGraphics

/// A loop selects complete strokes. Unlike moving ink with the lasso, tidying
/// should never redraw the rest of a long line just because it grazes the loop.
struct MagicSelection {
    let marks: [Mark]
    let labels: [String]
    let labelBounds: CGRect
    var isEmpty: Bool { marks.isEmpty && labels.isEmpty }

    @concurrent static func analyze(trace: [CGPoint], sheets: [(leaf: Leaf, origin: CGPoint)],
                                    tapRadius: CGFloat) async -> (Self, MagicCorrection?) {
        let selection = Self(trace: trace, sheets: sheets, tapRadius: tapRadius)
        return (selection, Task.isCancelled ? nil : MagicCorrection.fit(selection.marks))
    }

    init(trace: [CGPoint], sheets: [(leaf: Leaf, origin: CGPoint)], tapRadius: CGFloat) {
        let path = Self.outline(trace)
        let box = path.boundingBoxOfPath
        let tap = max(box.width, box.height) <= tapRadius
        // A linked stroke can have another copy on the far side of a seam.
        var excluded = Set<UUID>()
        for (leaf, _) in sheets {
            for link in leaf.mathLinks ?? [] {
                excluded.formUnion(link.source)
                if let ids = link.answer?.ids { excluded.formUnion(ids) }
                if let ids = link.graph?.ids { excluded.formUnion(ids) }
            }
        }
        var chosen = [Mark]()
        var text = [String]()
        var textBounds = CGRect.null
        for (leaf, origin) in sheets {
            if Task.isCancelled { break }
            let offset = CGSize(width: origin.x, height: origin.y)
            let local = box.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: -tapRadius, dy: -tapRadius)
            guard local.intersects(CGRect(origin: .zero, size: leaf.size)) else { continue }
            for mark in leaf.ink ?? [] where !mark.highlighted && mark.generatedMath != true && !excluded.contains(mark.id) {
                guard !mark.points.isEmpty,
                      local.intersects(mark.centerlineBounds.insetBy(dx: -1, dy: -1)) else { continue }
                if tap, let start = trace.first {
                    guard mark.hits(CGPoint(x: start.x - origin.x, y: start.y - origin.y), tolerance: tapRadius) else { continue }
                } else {
                    guard mark.points.allSatisfy({ path.contains(CGPoint(x: $0.x + origin.x, y: $0.y + origin.y), using: .evenOdd) }) else { continue }
                }
                excluded.insert(mark.id)
                chosen.append(mark.translated(by: offset))
            }
            for block in leaf.allText {
                let area = leaf.occupiedArea(for: block).offsetBy(dx: origin.x, dy: origin.y)
                let corners = [area.origin, CGPoint(x: area.maxX, y: area.minY),
                               CGPoint(x: area.minX, y: area.maxY), CGPoint(x: area.maxX, y: area.maxY)]
                if tap ? area.contains(trace.first ?? .zero) : corners.allSatisfy({ path.contains($0, using: .evenOdd) }) {
                    text.append(block.text)
                    textBounds = textBounds.union(area)
                }
            }
        }
        marks = tap ? Array(chosen.suffix(1)) : chosen
        labels = text
        labelBounds = textBounds
    }

    /// Dragging diagonally is a rectangular alternative to tracing a circle.
    static func outline(_ trace: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = trace.first, let last = trace.last else { return path }
        let dx = last.x - first.x, dy = last.y - first.y
        if min(abs(dx), abs(dy)) > 12, trace.allSatisfy({
            abs(($0.x - first.x) * dy - ($0.y - first.y) * dx) <= 4 * hypot(dx, dy)
        }) {
            path.addRect(CGRect(x: min(first.x, last.x), y: min(first.y, last.y), width: abs(dx), height: abs(dy)))
        } else {
            path.addLines(between: trace)
            path.closeSubpath()
        }
        return path
    }
}

struct MagicCorrection {
    enum Kind: Equatable {
        case table(rows: Int, columns: Int), rectangle, oval, circle, line, triangle

        var title: String {
            switch self {
            case let .table(rows, columns): "\(rows) × \(columns) table"
            case .rectangle: "Rectangle"
            case .oval: "Oval"
            case .circle: "Circle"
            case .line: "Straight line"
            case .triangle: "Triangle"
            }
        }
    }

    let kind: Kind
    let strokes: [Mark]
    var ids: Set<UUID> { Set(strokes.map(\.id)) }

    /// Replace ink in place, preserving the stacking order of annotations and
    /// highlights. A straightened stroke may enter or leave a canvas section.
    func applying(to original: Leaf, pieces: [Mark]? = nil) -> Leaf {
        let local = pieces ?? strokes
        var remaining = Dictionary(uniqueKeysWithValues: local.map { ($0.id, $0) })
        let changed = ids
        var page = original
        var ink = (original.ink ?? []).compactMap { mark in
            changed.contains(mark.id) ? remaining.removeValue(forKey: mark.id) : mark
        }
        ink.append(contentsOf: local.filter { remaining[$0.id] != nil })
        page.ink = ink
        return page
    }

    /// Use ordinary editable vector ink. Keeping the source IDs lets a single
    /// correction replace every copy of a seam-crossing stroke.
    private static func redraw(_ mark: Mark, _ points: [CGPoint]) -> Mark {
        Mark(id: mark.id, points: points, pigment: mark.pigment, width: mark.width, highlighted: false)
    }

    static func fit(_ marks: [Mark]) -> Self? {
        guard !marks.isEmpty else { return nil }
        let lines = marks.compactMap(Line.init)
        if marks.count == 1, let line = lines.first {
            return Self(kind: .line, strokes: [redraw(line.mark, line.snapped)])
        }
        // A grid can start as a single rough perimeter or four separate sides.
        let outline = marks.filter { isBox($0) }.max { area($0) < area($1) }
        if let grid = grid(lines, outline: nil) { return grid }
        if let outline, let grid = grid(lines, outline: outline) { return grid }
        guard marks.count == 1, let only = marks.first, let sample = closedSample(only) else { return nil }
        let box = only.centerlineBounds
        if outline != nil { return Self(kind: .rectangle, strokes: [redraw(only, rectangle(box))]) }
        let errors = sample.map { abs(hypot(($0.x - box.midX) * 2 / box.width, ($0.y - box.midY) * 2 / box.height) - 1) }
        if errors.max() ?? 1 < 0.32, errors.reduce(0, +) < CGFloat(errors.count) * 0.115 {
            let circle = min(box.width, box.height) / max(box.width, box.height) > 0.87
            let rx = (circle ? min(box.width, box.height) : box.width) / 2
            let ry = (circle ? min(box.width, box.height) : box.height) / 2
            var ring = (0..<96).map { index in
                let angle = CGFloat(index) * .pi / 48
                return CGPoint(x: box.midX + rx * cos(angle), y: box.midY + ry * sin(angle))
            }
            ring.append(ring[0])
            return Self(kind: circle ? .circle : .oval, strokes: [redraw(only, ring)])
        }
        guard let triangle = triangle(sample, in: box) else { return nil }
        return Self(kind: .triangle, strokes: [redraw(only, triangle)])
    }

    private struct Line {
        enum Axis { case horizontal, vertical, oblique }
        let mark: Mark
        let axis: Axis
        let level: CGFloat
        let low: CGFloat
        let high: CGFloat
        let snapped: [CGPoint]

        init?(_ mark: Mark) {
            guard let a = mark.points.first, let b = mark.points.last else { return nil }
            let dx = b.x - a.x, dy = b.y - a.y
            let length = hypot(dx, dy)
            guard length >= 22, pathLength(mark.points) < length * 1.32,
                  mark.points.allSatisfy({ abs(($0.x - a.x) * dy - ($0.y - a.y) * dx) < length * max(3, length * 0.08) }) else { return nil }
            self.mark = mark
            let horizontal = abs(dy) <= abs(dx) * 0.18
            axis = horizontal ? .horizontal : abs(dx) <= abs(dy) * 0.18 ? .vertical : .oblique
            level = horizontal ? (a.y + b.y) / 2 : (a.x + b.x) / 2
            low = horizontal ? min(a.x, b.x) : min(a.y, b.y)
            high = horizontal ? max(a.x, b.x) : max(a.y, b.y)
            switch axis {
            case .horizontal: snapped = [CGPoint(x: a.x, y: level), CGPoint(x: b.x, y: level)]
            case .vertical: snapped = [CGPoint(x: level, y: a.y), CGPoint(x: level, y: b.y)]
            case .oblique: snapped = [a, b]
            }
        }
    }

    private static func grid(_ lines: [Line], outline: Mark?) -> Self? {
        let horizontal = lines.filter { $0.axis == .horizontal }
        let vertical = lines.filter { $0.axis == .vertical }
        let frame: CGRect
        if let outline {
            frame = outline.centerlineBounds
        } else {
            guard let x = horizontal.max(by: { $0.high - $0.low < $1.high - $1.low }),
                  let y = vertical.max(by: { $0.high - $0.low < $1.high - $1.low }) else { return nil }
            frame = CGRect(x: x.low, y: y.low, width: x.high - x.low, height: y.high - y.low)
        }
        // Short strokes inside the cells are annotations, never grid lines.
        func spanning(_ group: [Line], from a: CGFloat, to b: CGFloat, low: CGFloat, high: CGFloat) -> [Line] {
            let slack = max(6, (b - a) * 0.16)
            let inset = outline == nil ? -max(6, (high - low) * 0.12) : 5
            return group.filter {
                abs($0.low - a) <= slack && abs($0.high - b) <= slack &&
                $0.level >= low + inset && $0.level <= high - inset
            }.sorted { $0.level < $1.level }
        }
        let rows = spanning(horizontal, from: frame.minX, to: frame.maxX, low: frame.minY, high: frame.maxY)
        let columns = spanning(vertical, from: frame.minY, to: frame.maxY, low: frame.minX, high: frame.maxX)
        guard !rows.isEmpty || !columns.isEmpty else { return nil }
        let box: CGRect
        if outline != nil {
            box = frame
        } else {
            guard rows.count >= 2, columns.count >= 2, let top = rows.first?.level, let bottom = rows.last?.level,
                  let left = columns.first?.level, let right = columns.last?.level,
                  abs(top - frame.minY) <= max(7, frame.height * 0.14), abs(bottom - frame.maxY) <= max(7, frame.height * 0.14),
                  abs(left - frame.minX) <= max(7, frame.width * 0.14), abs(right - frame.maxX) <= max(7, frame.width * 0.14)
            else { return nil }
            box = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }
        for group in [rows, columns] {
            guard zip(group, group.dropFirst()).allSatisfy({ $1.level - $0.level >= 6 }) else { return nil }
        }
        var strokes = outline.map { [redraw($0, rectangle(box))] } ?? []
        strokes += rows.map { redraw($0.mark, [CGPoint(x: box.minX, y: $0.level), CGPoint(x: box.maxX, y: $0.level)]) }
        strokes += columns.map { redraw($0.mark, [CGPoint(x: $0.level, y: box.minY), CGPoint(x: $0.level, y: box.maxY)]) }
        let adjustment = outline == nil ? -1 : 1
        let r = rows.count + adjustment, c = columns.count + adjustment
        return Self(kind: r == 1 && c == 1 ? .rectangle : .table(rows: r, columns: c), strokes: strokes)
    }

    private static func pathLength(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    private static func area(_ mark: Mark) -> CGFloat { mark.centerlineBounds.width * mark.centerlineBounds.height }

    private static func rectangle(_ box: CGRect) -> [CGPoint] {
        [box.origin, CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY),
         CGPoint(x: box.minX, y: box.maxY), box.origin]
    }

    // Sample by distance, so holding the tip on a corner doesn't bias the fit.
    private static func closedSample(_ mark: Mark) -> [CGPoint]? {
        let box = mark.centerlineBounds
        guard min(box.width, box.height) >= 18, let a = mark.points.first, let b = mark.points.last,
              hypot(a.x - b.x, a.y - b.y) <= min(box.width, box.height) * 0.32 else { return nil }
        let length = pathLength(mark.points)
        guard (1.35...2.55).contains(length / (box.width + box.height)) else { return nil }
        var result = [CGPoint]()
        var offset: CGFloat = 0
        for (start, end) in zip(mark.points, mark.points.dropFirst()) {
            let dx = end.x - start.x, dy = end.y - start.y
            let segment = hypot(dx, dy)
            while offset < segment && result.count < 64 {
                result.append(CGPoint(x: start.x + dx * offset / segment, y: start.y + dy * offset / segment))
                offset += length / 64
            }
            offset -= segment
        }
        return result.isEmpty ? nil : result
    }

    private static func isBox(_ mark: Mark) -> Bool {
        guard let points = closedSample(mark) else { return false }
        let box = mark.centerlineBounds
        let tolerance = min(box.width, box.height) * 0.14
        let gaps = points.map { min($0.x - box.minX, box.maxX - $0.x, $0.y - box.minY, box.maxY - $0.y) }
        return gaps.allSatisfy { $0 <= tolerance }
            && gaps.reduce(0, +) < CGFloat(gaps.count) * tolerance * 0.32
            && rectangle(box).dropLast().allSatisfy { corner in
                points.contains { hypot($0.x - corner.x, $0.y - corner.y) < tolerance * 1.5 }
            }
    }

    private static func triangle(_ points: [CGPoint], in box: CGRect) -> [CGPoint]? {
        func farthest(from p: CGPoint) -> CGPoint? {
            points.max { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) }
        }
        func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
            let x = b.x - a.x, y = b.y - a.y
            return abs((p.x - a.x) * y - (p.y - a.y) * x) / max(1, hypot(x, y))
        }
        guard let a = farthest(from: points[0]), let b = farthest(from: a),
              let c = points.max(by: { distance($0, a, b) < distance($1, a, b) }),
              distance(c, a, b) > min(box.width, box.height) * 0.45,
              points.allSatisfy({ min(distance($0, a, b), distance($0, b, c), distance($0, c, a)) <= min(box.width, box.height) * 0.09 })
        else { return nil }
        return [a, b, c, a]
    }
}
