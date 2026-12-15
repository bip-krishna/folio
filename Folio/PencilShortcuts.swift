import SwiftUI

/// PencilKit clears its preview after every stroke. The editor owns the
/// complete history, including typed edits, graphs and multi-section ink.
struct PencilHistory {
    let undo: (() -> Void)?
    let redo: (() -> Void)?
}

extension View {
    @ViewBuilder
    func folioPencilShortcuts(request: Binding<PencilPaletteRequest?>, tool: Binding<Tool>, pigment: Binding<Pigment>,
                              nib: Binding<CGFloat>, penTip: Binding<InkPenTip>, history: PencilHistory) -> some View {
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .pad {
            modifier(PencilShortcuts(request: request, tool: tool, pigment: pigment, nib: nib, penTip: penTip, history: history))
        } else {
            self
        }
        #else
        self
        #endif
    }
}

struct PencilPaletteRequest {
    let kind: PencilPalette
    let anchor: UnitPoint
}

enum PencilPalette: String, Identifiable {
    case tools = "Pencil tools"
    case colors = "Ink color"
    case attributes = "Ink settings"

    var id: Self { self }
}

#if os(iOS)
import UIKit

enum PencilCommand: Equatable {
    case select(Tool, tip: InkPenTip? = nil)
    case palette(PencilPalette)
    case none

    init(preference: UIPencilPreferredAction, tool: Tool, previous: Tool?) {
        switch preference {
        case .switchEraser:
            self = .select(tool == .erase ? previous ?? .pen : .erase)
        case .switchPrevious:
            self = previous.map { .select($0) } ?? .none
        case .showColorPalette:
            self = .palette(.colors)
        case .showInkAttributes:
            self = .palette(.attributes)
        case .showContextualPalette:
            self = .palette(.tools)
        default:
            // Includes disabled gestures, system-owned shortcuts and future actions.
            self = .none
        }
    }
}

struct PencilSelection: Equatable {
    let tool: Tool
    let tip: InkPenTip?

    init(_ tool: Tool, tip: InkPenTip? = nil) {
        self.tool = tool
        self.tip = tool == .pen ? tip : nil
    }
}

enum PencilEvent {
    case doubleTap, began(TimeInterval), ended(TimeInterval), cancelled
}

/// System gestures may arrive as one discrete event or as a continuous hold.
/// Change tools on contact so the first erase can happen before release.
struct PencilSwitch {
    private var held: (start: TimeInterval, original: PencilSelection, temporary: PencilSelection)?

    mutating func command(for event: PencilEvent, preference: UIPencilPreferredAction,
                          current: PencilSelection, previous: PencilSelection?) -> PencilCommand {
        switch event {
        case .cancelled:
            return restore(current)
        case .ended(let time):
            if let held {
                if time - held.start >= 0.32 { return restore(current) }
                self.held = nil
                return .none
            }
        case .began: held = nil
        case .doubleTap: break
        }

        let action = PencilCommand(preference: preference, tool: current.tool, previous: previous?.tool)
        guard case .select(let tool, _) = action else {
            if case .began = event { return .none }
            return action
        }
        let destination = PencilSelection(tool, tip: previous?.tip)
        if case .began(let time) = event {
            held = (time, current, destination)
        }
        return .select(tool, tip: destination.tip)
    }

    private mutating func restore(_ current: PencilSelection) -> PencilCommand {
        defer { held = nil }
        guard let held, current.tool == held.temporary.tool,
              held.temporary.tip == nil || current.tip == held.temporary.tip else { return .none }
        return .select(held.original.tool, tip: held.original.tip)
    }
}

private struct PencilShortcuts: ViewModifier {
    @Binding var request: PencilPaletteRequest?
    @Binding var tool: Tool
    @Binding var pigment: Pigment
    @Binding var nib: CGFloat
    @Binding var penTip: InkPenTip
    let history: PencilHistory
    @Environment(\.scenePhase) private var phase
    @AppStorage("folio.pen.lastWritingTip") private var lastPen = InkPenTip.monoline
    @State private var previous: PencilSelection?
    @State private var switching = PencilSwitch()
    private var selection: PencilSelection { PencilSelection(tool, tip: penTip) }
    private var anchor: UnitPoint { request?.anchor ?? .center }

    private var inspector: Binding<PencilPalette?> {
        Binding(get: { request?.kind == .tools ? nil : request?.kind }, set: { value in
            if value == nil, request?.kind != .tools { request = nil }
        })
    }

    private func toggle(_ requested: PencilPalette, at point: UnitPoint) {
        request = request?.kind == requested ? nil : PencilPaletteRequest(kind: requested, anchor: point)
    }

    private func perform(_ event: PencilEvent, _ preference: UIPencilPreferredAction, _ point: UnitPoint) {
        switch switching.command(for: event, preference: preference, current: selection, previous: previous) {
        case .select(let next, let tip):
            request = nil
            if let tip { penTip = tip }
            tool = next
            if UIAccessibility.isVoiceOverRunning {
                UIAccessibility.post(notification: .announcement, argument: tip?.title ?? next.rawValue.capitalized)
            }
        case .palette(let requested):
            toggle(requested, at: point)
        case .none:
            break
        }
    }

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(request?.kind == .tools ? SpatialTapGesture().onEnded { _ in
                if request?.kind == .tools { request = nil }
            } : nil)
            .background {
                PencilReceiver(perform: perform).accessibilityHidden(true)
            }
            .onChange(of: selection) { old, _ in previous = old }
            .onChange(of: penTip, initial: true) { _, next in
                if next != .pencil, lastPen != next { lastPen = next }
            }
            .onChange(of: phase) { _, new in
                if new != .active { perform(.cancelled, .ignore, .center) }
            }
            .overlay {
                if request?.kind == .tools {
                    PencilToolWheel(tool: $tool, pigment: $pigment, nib: $nib, penTip: $penTip,
                                    lastPen: lastPen, history: history,
                                    anchor: anchor, inspect: { request = PencilPaletteRequest(kind: $0, anchor: anchor) },
                                    close: { request = nil })
                }
            }
            .popover(item: inspector, attachmentAnchor: .point(anchor)) { kind in
                PencilPaletteView(kind: kind, tool: $tool, pigment: $pigment, nib: $nib, penTip: $penTip)
                    .presentationCompactAdaptation(.popover)
            }
    }
}

/// A passive surface in the editor's visible view hierarchy. Both the legacy
/// double-tap callback and Pencil Pro events feed the same preference handler.
private struct PencilReceiver: UIViewRepresentable {
    var perform: (PencilEvent, UIPencilPreferredAction, UnitPoint) -> Void

    func makeUIView(context: Context) -> ReceiverView { ReceiverView() }

    func updateUIView(_ view: ReceiverView, context: Context) {
        view.perform = perform
    }

    final class ReceiverView: UIView, UIPencilInteractionDelegate {
        var perform: ((PencilEvent, UIPencilPreferredAction, UnitPoint) -> Void)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            let interaction = UIPencilInteraction()
            interaction.delegate = self
            addInteraction(interaction)
        }

        required init?(coder: NSCoder) { nil }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            perform?(.doubleTap, UIPencilInteraction.preferredTapAction, .center)
        }

        @available(iOS 17.5, *)
        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            perform?(.doubleTap, UIPencilInteraction.preferredTapAction, anchor(for: tap.hoverPose?.location))
        }

        @available(iOS 17.5, *)
        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
            let event: PencilEvent
            switch squeeze.phase {
            case .began: event = .began(squeeze.timestamp)
            case .ended: event = .ended(squeeze.timestamp)
            case .cancelled: event = .cancelled
            default: return
            }
            perform?(event, UIPencilInteraction.preferredSqueezeAction, anchor(for: squeeze.hoverPose?.location))
        }

        private func anchor(for point: CGPoint?) -> UnitPoint {
            guard let point, bounds.width > 0, bounds.height > 0, bounds.contains(point) else { return .center }
            return UnitPoint(x: (point.x - bounds.minX) / bounds.width, y: (point.y - bounds.minY) / bounds.height)
        }
    }
}

private struct PencilPaletteView: View {
    let kind: PencilPalette
    @Binding var tool: Tool
    @Binding var pigment: Pigment
    @Binding var nib: CGFloat
    @Binding var penTip: InkPenTip
    @Environment(\.dismiss) private var dismiss
    @State private var showAttributes = false

    var body: some View {
        let brush = tool.isInkTool ? tool : .pen
        let colorsOnly = kind == .colors && !showAttributes
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(colorsOnly ? kind.rawValue : brush.brushName + " options")
                    .font(FolioStyle.display(22))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { dismiss() }.foregroundStyle(FolioStyle.accent)
            }
            InkInspector(tool: brush, pigment: $pigment, nib: $nib, penTip: $penTip,
                         colorsOnly: colorsOnly, pickedColor: {
                if colorsOnly { dismiss() }
            })
            if colorsOnly {
                Button { showAttributes = true } label: {
                    Label { Text("Width and line style") } icon: { FolioIcon("slider.horizontal.3") }
                }
                .frame(minHeight: 44)
            }
        }
        .font(.system(.subheadline, design: .rounded))
        .buttonStyle(.plain)
        .foregroundStyle(FolioStyle.ink)
        .padding(16)
        .frame(idealWidth: 340, maxWidth: 420)
        .presentationBackground(FolioStyle.sheet)
    }

}
#endif
