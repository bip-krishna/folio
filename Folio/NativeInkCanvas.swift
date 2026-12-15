#if os(iOS)
import PencilKit
import SwiftUI

struct NativeInkCanvas: UIViewRepresentable {
    let pageID: UUID
    let pageSize: CGSize
    let scale: CGFloat
    let pencilOnly: Bool
    let tool: Tool
    let pigment: Pigment
    let nib: CGFloat
    let penTip: InkPenTip
    private var preferences = StrokePreferences()
    var onCommit: (UUID, Mark) -> Void
    let hasGraphs: Bool
    var plotAtPoint: (CGPoint) -> NotebookPlot?
    var onPlotTouch: (PlotTouchUpdate) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(pageID: pageID, onCommit: onCommit)
    }

    func makeUIView(context: Context) -> Surface {
        let surface = Surface()
        let canvas = surface.canvas
        context.coordinator.surface = surface
        canvas.delegate = context.coordinator
        canvas.addGestureRecognizer(canvas.plotTouch)
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.isScrollEnabled = false
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.bounces = false
        canvas.minimumZoomScale = 0.01
        canvas.maximumZoomScale = 100
        // The notebook owns the page pinch. This canvas is scaled programmatically.
        canvas.pinchGestureRecognizer?.isEnabled = false
        canvas.maximumSupportedContentVersion = .version2
        canvas.showsHorizontalScrollIndicator = false
        canvas.showsVerticalScrollIndicator = false
        return surface
    }

    func updateUIView(_ surface: Surface, context: Context) {
        let canvas = surface.canvas
        canvas.plotTouch.plotAtPoint = plotAtPoint
        canvas.plotTouch.onUpdate = onPlotTouch
        canvas.plotTouch.isEnabled = hasGraphs && (tool.isInkTool || tool == .hand)
        if canvas.drawingGestureRecognizer.isEnabled != tool.isInkTool {
            canvas.drawingGestureRecognizer.isEnabled = tool.isInkTool
        }
        let coordinator = context.coordinator
        coordinator.onCommit = onCommit
        let policy: PKCanvasViewDrawingPolicy = pencilOnly || tool == .hand ? .pencilOnly : .anyInput
        if canvas.drawingPolicy != policy { canvas.drawingPolicy = policy }
        if canvas.pageSize != pageSize || canvas.zoomScale != scale {
            canvas.pageSize = pageSize
            canvas.contentSize = CGSize(width: pageSize.width * canvas.zoomScale, height: pageSize.height * canvas.zoomScale)
            canvas.setZoomScale(scale, animated: false)
            canvas.setContentOffset(.zero, animated: false)
        }
        let brush = tool.isInkTool ? Brush(highlighted: tool == .highlight, pigment: pigment, width: nib, tip: penTip,
                                           style: preferences.style(for: tool).wrappedValue,
                                           angle: preferences.angle * .pi / 180, followsRoll: preferences.followRoll,
                                           smoothing: preferences.smoothing(for: tool, tip: penTip).wrappedValue) : nil
        surface.configureTip(brush, scale: scale)
        if let brush { coordinator.select(brush, on: canvas) }
    }

    static func dismantleUIView(_ surface: Surface, coordinator: Coordinator) {
        surface.tip.isHidden = true
        coordinator.finish(on: surface.canvas)
    }

    /// Keep Pencil hover outside the PencilKit drawing view. Actual contact
    /// still goes directly to PencilKit, including tilt and pressure updates.
    final class Surface: UIView {
        let canvas = Canvas()
        let tip = UIView()
        private var brush: Brush?
        private var roll: CGFloat = 0
        var writing = false {
            didSet { tip.isHidden = true }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            canvas.frame = bounds
            canvas.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(canvas)
            tip.isHidden = true
            tip.isUserInteractionEnabled = false
            tip.accessibilityElementsHidden = true
            tip.layer.borderWidth = 1
            tip.layer.borderColor = UIColor.white.withAlphaComponent(0.85).cgColor
            addSubview(tip)
            let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered))
            hover.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
            hover.cancelsTouchesInView = false
            addGestureRecognizer(hover)
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard let target = super.hitTest(point, with: event) else { return nil }
            // UIKit may omit allTouches on a hover event. The recognizer
            // also filters by Pencil so a trackpad never draws a tip.
            if event?.type == .hover, event?.allTouches?.contains(where: { $0.type == .indirectPointer }) != true {
                return self
            }
            return target
        }

        func configureTip(_ newBrush: Brush?, scale: CGFloat) {
            if brush != newBrush {
                tip.isHidden = true
                roll = 0
            }
            brush = newBrush
            guard let brush else { return }
            let diameter = min(22, max(6, brush.inkWidth * scale))
            let height = brush.isCalligraphy ? max(3, diameter * 0.28) : diameter
            tip.bounds.size = CGSize(width: diameter, height: height)
            tip.layer.cornerRadius = height / 2
            tip.transform = brush.isCalligraphy ? CGAffineTransform(rotationAngle: brush.angle + roll) : .identity
            tip.backgroundColor = UIColor(cgColor: brush.pigment.color)
        }

        func setBarrelRoll(_ value: CGFloat) {
            guard !writing, let brush, brush.isCalligraphy, brush.followsRoll,
                  value.isFinite, abs(roll - value) > 0.015 else { return }
            roll = value
            canvas.tool = brush.inkingTool(roll: roll)
            tip.transform = CGAffineTransform(rotationAngle: brush.angle + roll)
        }

        @objc private func hovered(_ gesture: UIHoverGestureRecognizer) {
            let active = gesture.state == .began || gesture.state == .changed
            var enabled = true
            if #available(iOS 17.5, *) { enabled = UIPencilInteraction.prefersHoverToolPreview }
            if #available(iOS 26, *), active { setBarrelRoll(gesture.rollAngle) }
            showTip(at: active && enabled ? gesture.location(in: self) : nil, distance: gesture.zOffset)
        }

        func showTip(at point: CGPoint?, distance: CGFloat) {
            guard !writing, brush != nil, let point, bounds.contains(point), distance < 1 else {
                tip.isHidden = true
                return
            }
            tip.center = point
            tip.alpha = 0.72 * min(1, (1 - distance) * 2)
            tip.isHidden = false
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { tip.isHidden = true }
        }
    }

    final class Canvas: PKCanvasView {
        let plotTouch = PlotTouchGesture()
        var pageSize = CGSize.zero
        // The notebook owns the undo stack for ink, erasing and typed text.
        override var undoManager: UndoManager? { nil }
    }

    struct Brush: Equatable {
        let highlighted: Bool
        let pigment: Pigment
        let width: CGFloat
        let tip: InkPenTip
        var style: InkLineStyle = .solid
        var angle: CGFloat = .pi / 6
        var followsRoll = true
        var smoothing = InkSmoothing.off

        var isCalligraphy: Bool { !highlighted && tip == .calligraphy }

        var inkType: PKInkingTool.InkType {
            if highlighted { return .marker }
            switch tip {
            case .pen: return .pen
            case .monoline: return .monoline
            case .fountain: return .fountainPen
            case .pencil: return .pencil
            case .crayon: return .crayon
            case .watercolor: return .watercolor
            case .calligraphy:
                if #available(iOS 26, *) { return .reed }
                return .fountainPen
            }
        }

        var inkWidth: CGFloat {
            let range = inkType.validWidthRange
            return min(range.upperBound, max(range.lowerBound, width))
        }

        var nativeTool: PKInkingTool { inkingTool(roll: 0) }

        func finish(_ stroke: PKStroke) -> PKStroke {
            style.apply(to: stroke.stabilized(smoothing), width: inkWidth)
        }

        func inkingTool(roll: CGFloat) -> PKInkingTool {
            let color = UIColor(cgColor: pigment.color)
            if #available(iOS 26, *), isCalligraphy {
                return PKInkingTool(.reed, color: color, width: inkWidth, azimuth: angle + (followsRoll ? roll : 0))
            }
            return PKInkingTool(inkType, color: color, width: inkWidth)
        }
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate {
        weak var surface: Surface?
        let pageID: UUID
        var onCommit: (UUID, Mark) -> Void
        private var brush: Brush?
        private var toolStarts: [(date: Date, brush: Brush)] = []
        private var activeStart: Date?
        private var receivedCount = 0
        private var confirmed: [Mark] = []
        private var settling: Task<Void, Never>?

        init(pageID: UUID, onCommit: @escaping (UUID, Mark) -> Void) {
            self.pageID = pageID
            self.onCommit = onCommit
        }

        func select(_ newBrush: Brush, on canvas: PKCanvasView) {
            guard brush != newBrush else { return }
            brush = newBrush
            if #available(iOS 26, *) {
                let version: PKContentVersion = newBrush.isCalligraphy ? .version4 : .version2
                if canvas.maximumSupportedContentVersion != version {
                    canvas.maximumSupportedContentVersion = version
                }
            }
            canvas.tool = newBrush.nativeTool
        }

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            guard let brush else { return }
            surface?.writing = true
            let date = Date()
            activeStart = date
            toolStarts.append((date, brush))
        }

        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            let state = canvasView.drawingGestureRecognizer.state
            endUse(on: canvasView, cancelled: state == .cancelled || state == .failed)
        }

        func endUse(on canvas: PKCanvasView, cancelled: Bool) {
            surface?.writing = false
            if cancelled, let activeStart {
                toolStarts.removeAll { $0.date == activeStart }
            }
            activeStart = nil
            canvasViewDrawingDidChange(canvas)
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            captureConfirmed(from: canvasView)
            guard activeStart == nil, toolStarts.isEmpty, receivedCount > 0 else { return }

            // The synchronous paper canvas takes ownership in this transaction.
            // PencilKit stays empty between gestures, including when a popover
            // obscures the page. Its Metal tiles never replay saved handwriting.
            receivedCount = 0
            canvasView.drawing = PKDrawing()
            publish()
            settling?.cancel()
            settling = nil
        }

        private func captureConfirmed(from canvas: PKCanvasView) {
            let strokes = canvas.drawing.strokes
            guard strokes.count > receivedCount, let brush else { return }
            for stroke in strokes.dropFirst(receivedCount) {
                // A second stroke can begin before the first has final pressure.
                let started = stroke.path.creationDate
                let index = toolStarts.indices.min {
                    abs(toolStarts[$0].date.timeIntervalSince(started)) < abs(toolStarts[$1].date.timeIntervalSince(started))
                }
                let settings = index.map { toolStarts[$0].brush } ?? brush
                if let index { toolStarts.removeFirst(index + 1) }
                let styled = settings.finish(stroke)
                let mark = Mark(pencilStroke: styled, pageScale: 1, pigment: settings.pigment,
                                width: settings.inkWidth, highlighted: stroke.ink.inkType == .marker)
                confirmed.append(mark)
            }
            receivedCount = strokes.count
        }

        private func publish() {
            let completed = confirmed
            confirmed.removeAll(keepingCapacity: true)
            for mark in completed { onCommit(pageID, mark) }
        }

        func finish(on canvas: PKCanvasView) {
            // Navigation can detach the live surface while another stroke waits
            // for pressure. Save every confirmed stroke against its original leaf.
            activeStart = nil
            captureConfirmed(from: canvas)
            publish()
            guard !toolStarts.isEmpty else {
                canvas.delegate = nil
                return
            }
            settling = Task { @MainActor [self, canvas] in
                try? await Task.sleep(for: .seconds(2))
                captureConfirmed(from: canvas)
                publish()
                canvas.delegate = nil
                settling = nil
            }
        }
    }
}
#endif
