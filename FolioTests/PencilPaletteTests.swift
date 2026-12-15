#if os(iOS)
import PencilKit
import Testing
@testable import Folio

@MainActor
struct PencilPaletteTests {
    private func line(_ brush: NativeInkCanvas.Brush) -> PKStroke {
        let points = (0...28).map { i in
            PKStrokePoint(location: CGPoint(x: 10 + 5 * i, y: 20), timeOffset: Double(i) / 100,
                          size: CGSize(width: 4, height: 4), opacity: 1, force: 0.7, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: brush.nativeTool.ink, path: PKStrokePath(controlPoints: points, creationDate: Date()))
    }

    @Test(arguments: InkPenTip.available)
    func presetsProduceDistinctInks(_ tip: InkPenTip) {
        let range = PenWidth.range(for: .pen, tip: tip)
        let widths = PenWidth.allCases.map { $0.value(for: .pen, tip: tip) }
        #expect(Set(widths).count == 3)
        for value in widths + [range.lowerBound, range.upperBound] {
            let brush = NativeInkCanvas.Brush(highlighted: false, pigment: .rose, width: value, tip: tip)
            #expect(range.contains(value))
            #expect(abs(brush.nativeTool.width - value) < 0.01)
        }
    }

    @Test(arguments: InkPenTip.available)
    func penTipsSurviveStorageAndMovement(_ tip: InkPenTip) throws {
        let brush = NativeInkCanvas.Brush(highlighted: false, pigment: .cobalt, width: 4, tip: tip)
        #expect(brush.inkType.validWidthRange.contains(brush.nativeTool.width))
        let marker = NativeInkCanvas.Brush(highlighted: true, pigment: .rose, width: 12, tip: tip)
        #expect(marker.nativeTool.inkType == .marker)
        let source = line(brush)
        let ink = Mark(pencilStroke: source, pageScale: 1, pigment: .cobalt, width: 4, highlighted: false)
        let saved = try JSONEncoder().encode(ink.translated(by: CGSize(width: 13, height: -5)))
        let reopened = try JSONDecoder().decode(Mark.self, from: saved)
        let native = try #require(reopened.pencilDrawing?.strokes.first)
        #expect(brush.nativeTool.inkType == brush.inkType)
        // PencilKit may encode a constant-width monoline as a pen. Compare
        // the actual stored widths and rendered stroke in that case.
        if tip == .monoline {
            let expected = PKDrawing(strokes: [source]).transformed(using: CGAffineTransform(translationX: 13, y: -5))
            let bounds = CGRect(x: 0, y: 0, width: 190, height: 40)
            #expect(native.path.allSatisfy { $0.size == CGSize(width: 4, height: 4) })
            let image = reopened.pencilDrawing?.image(from: bounds, scale: 2).pngData()
            #expect(image != nil)
            #expect(image == expected.image(from: bounds, scale: 2).pngData())
        } else {
            #expect(native.ink.inkType == brush.inkType)
        }
        #expect(reopened.points.first == CGPoint(x: 23, y: 15))
        #expect(native.path.first?.location.applying(native.transform) == reopened.points.first)
        if tip == .calligraphy {
            #expect(reopened.extendedInk != nil)
            #expect(reopened.standardDrawing == nil)
        } else if tip == .monoline {
            #expect(String(decoding: saved, as: UTF8.self).contains("\"pencilDrawing\""))
        }
    }

    @Test func barrelRollRespectsTheAngleLockAndContact() throws {
        guard #available(iOS 26, *) else { return }
        var brush = NativeInkCanvas.Brush(highlighted: false, pigment: .cobalt, width: 5, tip: .calligraphy)
        let surface = NativeInkCanvas.Surface()
        let coordinator = NativeInkCanvas.Coordinator(pageID: UUID()) { _, _ in }
        surface.configureTip(brush, scale: 1)
        coordinator.select(brush, on: surface.canvas)
        #expect(brush.nativeTool.inkType == .reed)
        surface.setBarrelRoll(0.3)
        let angled = try #require(surface.canvas.tool as? PKInkingTool)
        #expect(abs(angled.azimuth - (brush.angle + 0.3)) < 0.01)
        surface.writing = true
        surface.setBarrelRoll(1.2)
        #expect((surface.canvas.tool as? PKInkingTool)?.azimuth == angled.azimuth)
        surface.writing = false
        brush.followsRoll = false
        surface.configureTip(brush, scale: 1)
        coordinator.select(brush, on: surface.canvas)
        surface.setBarrelRoll(0.9)
        let locked = try #require(surface.canvas.tool as? PKInkingTool)
        #expect(abs(locked.azimuth - brush.angle) < 0.01)
        #expect(surface.canvas.maximumSupportedContentVersion == .version4)
        coordinator.select(.init(highlighted: false, pigment: .cobalt, width: 3, tip: .fountain), on: surface.canvas)
        #expect(surface.canvas.maximumSupportedContentVersion == .version2)
    }

    @Test(arguments: InkLineStyle.allCases)
    func patternsRenderGapsAndKeepOneStroke(_ style: InkLineStyle) throws {
        let brush = NativeInkCanvas.Brush(highlighted: false, pigment: .cobalt, width: 4, tip: .monoline)
        let styled = style.apply(to: line(brush), width: brush.width)
        let mark = Mark(pencilStroke: styled, pageScale: 1, pigment: .cobalt, width: 4, highlighted: false)
        let reopened = try JSONDecoder().decode(Mark.self, from: JSONEncoder().encode(mark))
        let drawing = try #require(reopened.pencilDrawing)
        #expect(drawing.strokes.count == 1)
        let ctx = try #require(CGContext(data: nil, width: 160, height: 40, bitsPerComponent: 8, bytesPerRow: 640,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        PencilArtwork.draw(drawing, in: ctx, scale: 2)
        let rgba = try #require(ctx.data).assumingMemoryBound(to: UInt8.self)
        let coverage = (12..<148).map { x in rgba[(20 * 160 + x) * 4 + 3] > 30 }
        let gaps = zip(coverage, coverage.dropFirst()).filter { $0 && !$1 }.count
        #expect(coverage.contains(true))
        switch style {
        case .solid: #expect(gaps == 0)
        case .dashed: #expect((4...6).contains(gaps))
        case .dotted: #expect(gaps > 10)
        }
    }
}
#endif
