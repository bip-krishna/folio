#if os(iOS)
import SwiftUI

struct PencilToolWheel: View {
    @Binding var tool: Tool
    @Binding var pigment: Pigment
    @Binding var nib: CGFloat
    @Binding var penTip: InkPenTip
    let lastPen: InkPenTip
    let history: PencilHistory
    let anchor: UnitPoint
    let inspect: (PencilPalette) -> Void
    let close: () -> Void

    @State private var ring = Ring.tools
    @Environment(\.accessibilityReduceTransparency) private var opaque

    private var preferences = StrokePreferences()
    private enum Ring { case tools, tips, colors, widths, styles }
    private let tools: [Tool] = [.highlight, .erase, .lasso, .magic, .text, .hand]
    private var brush: Tool { tool.isInkTool ? tool : .pen }
    private var lineStyle: Binding<InkLineStyle> { preferences.style(for: brush) }

    var body: some View {
        GeometryReader { area in
            let diameter: CGFloat = 272
            let available = max(1, min(area.size.width, area.size.height) - 8)
            if available >= diameter {
                wheel(diameter).position(Self.center(for: anchor, in: area.size, diameter: diameter))
            } else {
                // Keep 44-point targets when a keyboard leaves very little room.
                ScrollView([.horizontal, .vertical]) { wheel(diameter) }
                    .frame(width: min(diameter, area.size.width), height: min(diameter, area.size.height))
                    .position(x: area.size.width / 2, y: area.size.height / 2)
            }
        }
    }

    private func wheel(_ diameter: CGFloat) -> some View {
        ZStack {
            surface.allowsHitTesting(false)
            switch ring {
            case .tools: toolButtons(diameter)
            case .tips: tipButtons(diameter)
            case .styles: styleButtons(diameter)
            case .colors:
                let choices = brush.quickColors
                ForEach(Array(choices.enumerated()), id: \.element) { index, color in
                    button(color.label, symbol: "circle.fill", selected: color == pigment, swatch: color) {
                        pigment = color
                        tool = brush
                        close()
                    }
                    .position(slot(index, of: choices.count + 1, diameter: diameter))
                }
                button("All ink colors", symbol: "ellipsis") { openInspector(.colors) }
                    .position(slot(choices.count, of: choices.count + 1, diameter: diameter))
            case .widths:
                ForEach(Array(PenWidth.allCases.enumerated()), id: \.element) { index, width in
                    let value = width.value(for: brush, tip: penTip)
                    button(width.label, symbol: "circle.fill", selected: abs(value - nib) < 0.01,
                           dot: CGFloat(6 + index * 5), titled: true) {
                        nib = value
                        tool = brush
                        close()
                    }
                    .position(slot(index, of: 4, diameter: diameter, titled: true))
                }
                button("Brush options", symbol: "slider.horizontal.3") { openInspector(.attributes) }
                    .position(slot(3, of: 4, diameter: diameter))
            }
            hub.offset(y: ring == .tips ? 6 : 0)
        }
        .frame(width: diameter, height: diameter)
        .buttonStyle(.plain)
        .foregroundStyle(FolioStyle.ink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pencil toolkit")
        .accessibilityIdentifier("pencilWheel")
        .accessibilityAction(.escape, close)
    }

    @ViewBuilder private func toolButtons(_ diameter: CGFloat) -> some View {
        let count = tools.count + 6
        let writingTip = InkPenTip.available.contains(lastPen) && lastPen != .pencil ? lastPen : .monoline
        let tip = penTip == .pencil ? writingTip : penTip
        button("Pen", symbol: tip.symbol, selected: tool == .pen && penTip != .pencil) { choose(tip) }
            .position(slot(0, of: count, diameter: diameter))
        button("Pencil", symbol: InkPenTip.pencil.symbol, selected: tool == .pen && penTip == .pencil) { choose(.pencil) }
            .position(slot(1, of: count, diameter: diameter))
        ForEach(Array(tools.enumerated()), id: \.element) { index, item in
            button(item.rawValue.capitalized, symbol: item.symbol, selected: item == tool, tint: item.selectionTint) {
                tool = item
                close()
            }
            .position(slot(index + 2, of: count, diameter: diameter))
        }
        button("Brush options", symbol: "slider.horizontal.3") { openInspector(.attributes) }
            .position(slot(count - 4, of: count, diameter: diameter))
        button("Line style", symbol: "line.diagonal", sample: lineStyle.wrappedValue) { ring = .styles }
            .position(slot(count - 3, of: count, diameter: diameter))
        button("Stroke width", symbol: "lineweight") { ring = .widths }
            .position(slot(count - 2, of: count, diameter: diameter))
        button("Ink color", symbol: "paintpalette", swatch: pigment) { ring = .colors }
            .position(slot(count - 1, of: count, diameter: diameter))
    }

    private func openInspector(_ kind: PencilPalette) {
        tool = brush
        inspect(kind)
    }

    private func choose(_ tip: InkPenTip) {
        penTip = tip
        tool = .pen
        close()
    }

    private func tipButtons(_ diameter: CGFloat) -> some View {
        let choices = InkPenTip.available
        return ForEach(Array(choices.enumerated()), id: \.element) { index, tip in
            button(tip.title, symbol: tip.symbol, selected: penTip == tip, titled: true) { choose(tip) }
                .position(slot(index, of: choices.count, diameter: diameter, titled: true))
        }
    }

    private func styleButtons(_ diameter: CGFloat) -> some View {
        ForEach(Array(InkLineStyle.allCases.enumerated()), id: \.element) { index, style in
            button(style.title, symbol: "line.diagonal", selected: style == lineStyle.wrappedValue,
                   titled: true, sample: style) {
                lineStyle.wrappedValue = style
                tool = brush
                close()
            }
            .position(slot(index, of: InkLineStyle.allCases.count, diameter: diameter, titled: true))
        }
    }

    private var hub: some View {
        VStack(spacing: 4) {
            if ring == .tools {
                Button { ring = .tips } label: {
                    HStack(spacing: 4) {
                        Text("Pen tips")
                        Image(systemName: "chevron.forward").font(.caption2.bold())
                    }
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .frame(width: 94, height: 44)
                    .background(FolioStyle.blush, in: Capsule())
                    .overlay { Capsule().strokeBorder(FolioStyle.line) }
                }
                .accessibilityIdentifier("wheel-Pen tips")
                .accessibilityValue(penTip.title)
            }
            HStack(spacing: 2) {
                historyButton("Undo", symbol: "arrow.uturn.backward", action: history.undo)
                Divider().frame(height: 18)
                historyButton("Redo", symbol: "arrow.uturn.forward", action: history.redo)
            }
            .padding(.horizontal, 3)
            .background(FolioStyle.sheet, in: Capsule())
            .overlay { Capsule().strokeBorder(FolioStyle.line) }
            Button {
                if ring == .tools { close() } else { ring = .tools }
            } label: {
                Image(systemName: ring == .tools ? "xmark" : "chevron.backward")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(FolioStyle.sheet, in: Circle())
                    .overlay { Circle().strokeBorder(FolioStyle.line) }
            }
            .accessibilityLabel(ring == .tools ? "Close toolkit" : "Back to tools")
        }
    }
    private func historyButton(_ title: String, symbol: String, action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(action == nil)
        .opacity(action == nil ? 0.38 : 1)
        .accessibilityIdentifier("wheel-" + title)
        .accessibilityLabel(title)
        .help(title)
    }

    // Keep every target inside the editor when the tip hovers near an edge.
    nonisolated static func center(for anchor: UnitPoint, in size: CGSize, diameter: CGFloat) -> CGPoint {
        func coordinate(_ unit: CGFloat, length: CGFloat) -> CGFloat {
            let margin = min(length / 2, diameter / 2 + 4)
            return min(max(unit * length, margin), length - margin)
        }
        return CGPoint(x: coordinate(anchor.x, length: size.width), y: coordinate(anchor.y, length: size.height))
    }

    private func slot(_ index: Int, of count: Int, diameter: CGFloat, titled: Bool = false) -> CGPoint {
        let angle = CGFloat(index) / CGFloat(count) * 2 * .pi - .pi / 2
        let radius = diameter / 2 - (titled ? 39 : 28)
        return CGPoint(x: diameter / 2 + cos(angle) * radius, y: diameter / 2 + sin(angle) * radius)
    }

    @ViewBuilder private var surface: some View {
        let thickness: CGFloat = ring == .tools || ring == .colors ? 54 : 78
        let rim = Circle().inset(by: thickness / 2).stroke(style: StrokeStyle(lineWidth: thickness))
        if opaque {
            rim.fill(FolioStyle.sheet).shadow(color: .black.opacity(0.15), radius: 3, y: 2)
        } else if #available(iOS 26, *) {
            Color.clear.glassEffect(.regular, in: rim)
        } else {
            rim.fill(.regularMaterial).shadow(color: .black.opacity(0.15), radius: 3, y: 2)
        }
    }

    private func button(_ label: String, symbol: String, selected: Bool = false,
                        tint: Color = FolioStyle.blush, swatch: Pigment? = nil, dot: CGFloat? = nil,
                        titled: Bool = false, sample: InkLineStyle? = nil,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                if let sample {
                    LineSample(style: sample).scaleEffect(titled ? 1 : 0.65)
                } else if let swatch {
                    Circle().fill(Color(cgColor: swatch.color))
                        .overlay { Circle().strokeBorder(FolioStyle.ink.opacity(0.4)) }
                        .frame(width: 20, height: 20)
                } else {
                    Image(systemName: symbol).font(.system(size: dot ?? (titled ? 17 : 20), weight: .medium))
                }
                if titled {
                    Text(label).font(.system(.caption, design: .rounded).weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.72)
                }
            }
            .frame(width: titled ? 76 : 44, height: 44)
            .background {
                if selected {
                    Capsule().fill(tint)
                        .overlay { Capsule().strokeBorder(FolioStyle.ink.opacity(0.55)) }
                }
            }
            .contentShape(Capsule())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier("wheel-" + label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(label)
    }
}
#endif
