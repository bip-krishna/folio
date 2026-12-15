#if os(iOS)
import PencilKit
import XCTest
@testable import Folio

@MainActor
final class NativeInkCanvasTests: XCTestCase {
    private let pen = NativeInkCanvas.Brush(highlighted: false, pigment: .ocean, width: 3, tip: .pen)

    private final class HoverEvent: UIEvent {
        override var type: UIEvent.EventType { .hover }
    }

    func testHoverIsSeparatedFromNativeDrawingAndGraphGestures() throws {
        let surface = NativeInkCanvas.Surface(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let point = CGPoint(x: 130, y: 70)
        let hover = try XCTUnwrap(surface.gestureRecognizers?.compactMap { $0 as? UIHoverGestureRecognizer }.first)
        XCTAssertEqual(hover.allowedTouchTypes, [NSNumber(value: UITouch.TouchType.pencil.rawValue)])
        XCTAssertFalse(hover.cancelsTouchesInView)
        XCTAssertTrue(surface.hitTest(point, with: HoverEvent()) === surface)
        XCTAssertNil(surface.hitTest(CGPoint(x: -1, y: 50), with: HoverEvent()))
        let touched = try XCTUnwrap(surface.hitTest(point, with: nil))
        XCTAssertTrue(touched.isDescendant(of: surface.canvas))
        XCTAssertFalse(surface.tip.isUserInteractionEnabled)
    }

    func testTipIsRoundTransientAndNeverSavedAsInk() {
        let surface = NativeInkCanvas.Surface(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
        let coordinator = NativeInkCanvas.Coordinator(pageID: UUID()) { _, _ in XCTFail("A hover cannot commit ink") }
        coordinator.surface = surface
        coordinator.select(pen, on: surface.canvas)
        surface.configureTip(pen, scale: 4)
        let point = CGPoint(x: 120, y: 80)
        surface.showTip(at: point, distance: 0.2)
        XCTAssertFalse(surface.tip.isHidden)
        XCTAssertEqual(surface.tip.center, point)
        XCTAssertEqual(surface.tip.bounds.size, CGSize(width: 12, height: 12))
        XCTAssertEqual(surface.tip.layer.cornerRadius, 6)
        XCTAssertEqual(surface.tip.layer.shadowOpacity, 0)
        let near = surface.tip.alpha
        surface.showTip(at: point, distance: 0.8)
        XCTAssertLessThan(surface.tip.alpha, near)
        coordinator.canvasViewDidBeginUsingTool(surface.canvas)
        XCTAssertTrue(surface.tip.isHidden)
        surface.showTip(at: point, distance: 0)
        XCTAssertTrue(surface.tip.isHidden)
        coordinator.endUse(on: surface.canvas, cancelled: true)
        surface.showTip(at: point, distance: 0.3)
        XCTAssertFalse(surface.tip.isHidden)
        surface.showTip(at: nil, distance: 1)
        XCTAssertTrue(surface.tip.isHidden)
        surface.showTip(at: point, distance: 0.1)
        surface.configureTip(nil, scale: 1)
        XCTAssertTrue(surface.tip.isHidden)
        XCTAssertTrue(surface.canvas.drawing.strokes.isEmpty)
    }

    private func stroke(at point: CGPoint, date: Date = Date()) -> PKStroke {
        let samples = [point, CGPoint(x: point.x + 18, y: point.y + 7)].enumerated().map { index, location in
            PKStrokePoint(location: location, timeOffset: Double(index) / 90, size: CGSize(width: 3, height: 3),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: pen.nativeTool.ink, path: PKStrokePath(controlPoints: samples, creationDate: date))
    }

    func testGraphInputAllowsPencilKitToWriteDuringAFingerGesture() {
        let scroll = UIScrollView()
        let canvas = NativeInkCanvas.Canvas()
        scroll.addSubview(canvas)
        canvas.drawingPolicy = .pencilOnly
        let touch = canvas.plotTouch
        canvas.addGestureRecognizer(touch)
        XCTAssertEqual(touch.allowedTouchTypes, [NSNumber(value: UITouch.TouchType.direct.rawValue)])
        XCTAssertFalse(touch.cancelsTouchesInView)
        XCTAssertTrue(touch.gestureRecognizer(touch, shouldRecognizeSimultaneouslyWith: canvas.drawingGestureRecognizer))
        XCTAssertFalse(touch.gestureRecognizer(touch, shouldBeRequiredToFailBy: canvas.drawingGestureRecognizer))
        XCTAssertTrue(touch.gestureRecognizer(touch, shouldBeRequiredToFailBy: scroll.panGestureRecognizer))
    }

    func testFinalStrokeMovesToPageExactlyOnceAndClearsLiveCanvas() throws {
        let pageID = UUID()
        var additions = [Mark]()
        let coordinator = NativeInkCanvas.Coordinator(pageID: pageID) { id, mark in
            XCTAssertEqual(id, pageID)
            additions.append(mark)
        }
        let canvas = PKCanvasView()
        coordinator.select(pen, on: canvas)
        XCTAssertTrue(canvas.drawing.strokes.isEmpty)
        coordinator.canvasViewDidBeginUsingTool(canvas)
        coordinator.canvasViewDidEndUsingTool(canvas)
        let native = PKDrawing(strokes: [stroke(at: .zero)])
        canvas.drawing = native
        coordinator.canvasViewDrawingDidChange(canvas)
        XCTAssertEqual(additions.count, 1)
        XCTAssertEqual(additions.first?.pencilDrawing?.bounds, native.bounds)
        XCTAssertTrue(canvas.drawing.strokes.isEmpty)
        // Undo in the editor removes the persisted mark. A late delegate
        // notification must never republish the cleared stroke.
        additions.removeAll()
        coordinator.canvasViewDrawingDidChange(canvas)
        coordinator.finish(on: canvas)
        XCTAssertTrue(additions.isEmpty)
    }

    func testRapidStrokesSettleTogetherWithOriginalSettings() throws {
        var saved = [Mark]()
        let coordinator = NativeInkCanvas.Coordinator(pageID: UUID()) { _, mark in saved.append(mark) }
        let canvas = PKCanvasView()
        coordinator.select(pen, on: canvas)
        coordinator.canvasViewDidBeginUsingTool(canvas)
        let first = stroke(at: .zero)
        coordinator.canvasViewDidEndUsingTool(canvas)
        let next = NativeInkCanvas.Brush(highlighted: false, pigment: .rose, width: 7, tip: .fountain)
        coordinator.select(next, on: canvas)
        coordinator.canvasViewDidBeginUsingTool(canvas)
        canvas.drawing = PKDrawing(strokes: [first])
        coordinator.canvasViewDrawingDidChange(canvas)
        XCTAssertTrue(saved.isEmpty)
        XCTAssertEqual(canvas.drawing.strokes.count, 1)
        let second = stroke(at: CGPoint(x: 70, y: 85))
        coordinator.canvasViewDidEndUsingTool(canvas)
        canvas.drawing = PKDrawing(strokes: [first, second])
        coordinator.canvasViewDrawingDidChange(canvas)
        XCTAssertEqual(saved.map(\.pigment), [pen.pigment, next.pigment])
        XCTAssertEqual(saved.map(\.width), [pen.width, next.width])
        XCTAssertTrue(canvas.drawing.strokes.isEmpty)
    }

    func testCancellingTheNextStrokePublishesEarlierConfirmedInk() {
        var saved = [Mark]()
        let coordinator = NativeInkCanvas.Coordinator(pageID: UUID()) { _, mark in saved.append(mark) }
        let canvas = PKCanvasView()
        coordinator.select(pen, on: canvas)
        coordinator.canvasViewDidBeginUsingTool(canvas)
        let first = stroke(at: .zero)
        coordinator.canvasViewDidEndUsingTool(canvas)
        coordinator.canvasViewDidBeginUsingTool(canvas)
        canvas.drawing = PKDrawing(strokes: [first])
        coordinator.canvasViewDrawingDidChange(canvas)
        coordinator.endUse(on: canvas, cancelled: true)
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(canvas.drawing.strokes.isEmpty)
    }

    func testPageSwitchSavesConfirmedAndDelayedInkToTheOriginalLeaf() {
        let originalPage = UUID()
        var saved = [UUID]()
        let coordinator = NativeInkCanvas.Coordinator(pageID: originalPage) { id, _ in saved.append(id) }
        let canvas = PKCanvasView()
        coordinator.select(pen, on: canvas)
        coordinator.canvasViewDidBeginUsingTool(canvas)
        let first = stroke(at: .zero)
        coordinator.canvasViewDidEndUsingTool(canvas)
        coordinator.canvasViewDidBeginUsingTool(canvas)
        let second = stroke(at: CGPoint(x: 30, y: 50))
        canvas.drawing = PKDrawing(strokes: [first])
        coordinator.finish(on: canvas)
        XCTAssertEqual(saved, [originalPage])
        canvas.drawing = PKDrawing(strokes: [first, second])
        coordinator.canvasViewDrawingDidChange(canvas)
        coordinator.canvasViewDrawingDidChange(canvas)
        XCTAssertEqual(saved, [originalPage, originalPage])
    }
}
#endif
