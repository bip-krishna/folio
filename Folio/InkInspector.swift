import SwiftUI

struct InkInspector: View {
    let tool: Tool
    @Binding var pigment: Pigment
    @Binding var nib: CGFloat
    @Binding var penTip: InkPenTip
    var colorsOnly = false
    var pickedColor: (() -> Void)?
    private var preferences = StrokePreferences()
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ViewThatFits(in: .vertical) {
            controls.fixedSize(horizontal: false, vertical: true)
            ScrollView { controls }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            #if os(iOS)
            if tool == .pen && !colorsOnly {
                sectionTitle("Pen tips")
                penTips
                if penTip == .calligraphy {
                    HStack {
                        RoundedRectangle(cornerRadius: 1.5).fill(FolioStyle.ink.gradient)
                            .frame(width: 23, height: 5)
                            .rotationEffect(.degrees(preferences.angle))
                            .accessibilityHidden(true)
                        Slider(value: preferences.$angle, in: -90...90, step: 1) { Text("Nib angle") }
                            .accessibilityIdentifier("inkNibAngle")
                            .accessibilityValue("\(Int(preferences.angle)) degrees")
                        Text("\(Int(preferences.angle))°").monospacedDigit()
                    }
                    if UIDevice.current.userInterfaceIdiom == .pad {
                        Toggle("Follow Pencil Pro barrel roll", isOn: preferences.$followRoll)
                            .accessibilityIdentifier("inkBarrelRoll")
                    }
                }
            }
            if !colorsOnly {
                HStack(spacing: 4) {
                    ForEach(InkLineStyle.allCases, id: \.self) { style in
                        let selected = preferences.style(for: tool).wrappedValue == style
                        Button { preferences.style(for: tool).wrappedValue = style } label: {
                            VStack(spacing: 3) {
                                LineSample(style: style)
                                Text(style.title).font(.caption.weight(.medium))
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .folioRelief(RoundedRectangle(cornerRadius: 12),
                                         color: selected ? tool.selectionTint : FolioStyle.cream, selected: selected)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("inkStyle-" + style.rawValue)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                smoothingMenu
            }
            #endif

            HStack {
                sectionTitle("Color")
                Spacer()
                Text(pigment.label)
                    .foregroundStyle(FolioStyle.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                CustomInkColors(tool: tool, pigment: $pigment, showsRemembered: true, slot: 40)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 5), spacing: 1) {
                ForEach(tool.colors, id: \.self) { color in
                    InkSwatch(color: color, selected: color == pigment, slot: 44) {
                        pigment = color
                        pickedColor?()
                    }
                    .accessibilityIdentifier("inkColor-" + color.rawValue)
                }
            }

            if !colorsOnly {
                HStack {
                    sectionTitle("Width")
                    Spacer()
                    Text(inkWidthLabel(nib)).monospacedDigit().foregroundStyle(FolioStyle.muted)
                }
                HStack(spacing: 4) {
                    ForEach(PenWidth.allCases, id: \.self) { size in
                        InkWidthChoice(size: size, tool: tool, penTip: penTip, nib: $nib, labelled: true, slot: 44)
                            .accessibilityIdentifier("inkWidth-" + size.label.lowercased())
                    }
                }
                Slider(value: $nib, in: PenWidth.range(for: tool, tip: penTip), step: tool == .highlight ? 1 : 0.1) {
                    Text("Stroke width")
                }
                .tint(FolioStyle.accent)
                .accessibilityValue(inkWidthLabel(nib))
                .accessibilityIdentifier("inkWidthSlider")
            }
        }
        .font(.system(.subheadline, design: .rounded))
        .buttonStyle(.plain)
    }

    private var penTips: some View {
        let tips = InkPenTip.available
        // Keep the longer names on the wider second row. Older systems
        // offer six tips, which fit in two equal rows.
        let columns = textSize.isAccessibilitySize ? 1 : textSize > .xLarge ? 2 : (tips.count + 1) / 2
        return VStack(spacing: 5) {
            ForEach(Array(stride(from: 0, to: tips.count, by: columns)), id: \.self) { start in
                HStack(spacing: 5) {
                    ForEach(tips.dropFirst(start).prefix(columns), id: \.self) { tip in
                        Button { penTip = tip } label: {
                            VStack(spacing: 2) {
                                FolioIcon(tip.symbol, size: 25)
                                Text(tip.title).font(.system(.caption, design: .rounded).weight(.semibold))
                                    .lineLimit(textSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8)
                            }
                            .padding(.vertical, 4)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .folioRelief(RoundedRectangle(cornerRadius: 12),
                                         color: tip == penTip ? FolioStyle.blush : FolioStyle.cream,
                                         selected: tip == penTip)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(tip.title)
                        .accessibilityIdentifier("inkTip-" + tip.rawValue)
                        .accessibilityAddTraits(tip == penTip ? .isSelected : [])
                    }
                }
            }
        }
    }

    private var smoothingMenu: some View {
        let level = preferences.smoothing(for: tool, tip: penTip)
        return Menu {
            Picker("Smooth on lift", selection: level) {
                ForEach(InkSmoothing.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            Divider()
            Button("Use \(level.wrappedValue.title) for all brushes") {
                preferences.smoothAll(level.wrappedValue)
            }
        } label: {
            HStack {
                Text("Smooth on lift").fontWeight(.medium)
                Spacer()
                Text(level.wrappedValue.title).foregroundStyle(FolioStyle.accent)
                FolioIcon("chevron.up.chevron.down", size: 13)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Smooth on lift")
        .accessibilityValue(level.wrappedValue.title)
        .accessibilityIdentifier("inkStabilize")
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).fontWeight(.semibold).accessibilityAddTraits(.isHeader)
    }
}

struct LineSample: View {
    let style: InkLineStyle

    var body: some View {
        let dash: [CGFloat] = switch style {
        case .solid: []
        case .dashed: [7, 6]
        case .dotted: [0.1, 6]
        }
        Path { line in
            line.move(to: CGPoint(x: 2, y: 6))
            line.addLine(to: CGPoint(x: 38, y: 6))
        }
        .stroke(style: StrokeStyle(lineWidth: 2.8, lineCap: .round, dash: dash))
        .frame(width: 40, height: 12)
        .accessibilityHidden(true)
    }
}

struct QuickInkStrip: View {
    let tool: Tool
    let penTip: InkPenTip
    @Binding var pigment: Pigment
    @Binding var nib: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            choices(slot: 44)
            choices(slot: 36)
            ScrollView(.horizontal) { choices(slot: 36) }
                .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 5)
        .folioGlass(Capsule())
        .padding(.horizontal, 6)
        .font(.system(.caption, design: .rounded))
        .buttonStyle(FolioPress())
    }

    private func choices(slot: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(tool.quickColors, id: \.self) { color in
                InkSwatch(color: color, selected: color == pigment, slot: slot) { pigment = color }
                    .accessibilityIdentifier("quickInk-" + color.rawValue)
            }
            CustomInkColors(tool: tool, pigment: $pigment, showsRemembered: false, slot: slot)
            Rectangle().fill(FolioStyle.line).frame(width: 1, height: 17).padding(.horizontal, 4)
            ForEach(PenWidth.allCases, id: \.self) { size in
                InkWidthChoice(size: size, tool: tool, penTip: penTip, nib: $nib, labelled: false, slot: slot)
                    .accessibilityIdentifier("quickWidth-" + size.label.lowercased())
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct CustomInkColors: View {
    let tool: Tool
    @Binding var pigment: Pigment
    let showsRemembered: Bool
    let slot: CGFloat

    @AppStorage("folio.pen.lastCustomColor") private var lastPen = ""
    @AppStorage("folio.marker.lastCustomColor") private var lastMarker = ""

    private var customSwatch: Pigment? {
        if pigment.isCustom { return pigment }
        return Pigment(rawValue: tool == .highlight ? lastMarker : lastPen)
    }

    private var pickerColor: Binding<CGColor> {
        Binding(get: { (customSwatch ?? pigment).color }, set: { value in
            guard let chosen = Pigment(customColor: value) else { return }
            if tool == .highlight { lastMarker = chosen.rawValue }
            else { lastPen = chosen.rawValue }
            pigment = chosen
        })
    }

    var body: some View {
        if let swatch = customSwatch, showsRemembered || pigment == swatch {
            InkSwatch(color: swatch, selected: pigment == swatch, slot: slot) { pigment = swatch }
                .accessibilityIdentifier((showsRemembered ? "inkColor-" : "quickInk-") + swatch.rawValue)
        }
        ColorPicker("Add custom ink color", selection: pickerColor, supportsOpacity: false)
            .labelsHidden()
            .overlay {
                FolioIcon("plus", size: 10)
                    .padding(2)
                    .background(FolioStyle.sheet, in: Circle())
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .frame(width: slot, height: 44)
            .accessibilityLabel("Add custom ink color")
            .accessibilityIdentifier(showsRemembered ? "customInkPicker" : "quickCustomInkPicker")
            .help("Add custom ink color")
    }
}

/// Catch light at the rim, leaving the center at the exact pigment color.
struct InkDrop: View {
    let color: Pigment
    let diameter: CGFloat

    var body: some View {
        Circle().fill(Color(cgColor: color.color))
            .overlay {
                Circle().fill(LinearGradient(
                    stops: [.init(color: .white.opacity(0.68), location: 0),
                            .init(color: .clear, location: 0.39),
                            .init(color: .clear, location: 0.62),
                            .init(color: .black.opacity(0.22), location: 1)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().strokeBorder(FolioStyle.ink.opacity(0.3), lineWidth: 0.75)
                Ellipse().fill(.white.opacity(0.8))
                    .frame(width: diameter * 0.31, height: diameter * 0.14)
                    .rotationEffect(.degrees(-27))
                    .offset(x: -diameter * 0.14, y: -diameter * 0.25)
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: FolioStyle.ink.opacity(0.16), radius: 1.2, y: 1.3)
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct InkSwatch: View {
    let color: Pigment
    let selected: Bool
    let slot: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if selected {
                    Circle().strokeBorder(FolioStyle.ink, lineWidth: 1.8)
                        .frame(width: 29, height: 29)
                }
                InkDrop(color: color, diameter: 22)
            }
            .frame(width: slot, height: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(color.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(color.label)
    }
}

private struct InkWidthChoice: View {
    let size: PenWidth
    let tool: Tool
    let penTip: InkPenTip
    @Binding var nib: CGFloat
    let labelled: Bool
    let slot: CGFloat

    var body: some View {
        let width = size.value(for: tool, tip: penTip)
        let selected = abs(nib - width) < 0.01
        Button {
            nib = width
        } label: {
            Group {
                if labelled {
                    HStack(spacing: 5) {
                        dot
                        Text(size.label).font(.system(.caption, design: .rounded).weight(.medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 38)
                } else {
                    dot.frame(width: 28, height: 28)
                }
            }
            .background {
                if selected { Color.clear.folioRelief(Capsule(), color: tool.selectionTint, selected: true) }
            }
            .frame(minWidth: slot, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(size.label), \(inkWidthLabel(width))")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("\(size.label), \(inkWidthLabel(width))")
    }

    private var dot: some View {
        let diameter = size.rawValue * 1.6 + 2.5
        return Circle().fill(FolioStyle.ink).frame(width: diameter, height: diameter)
    }
}

func inkWidthLabel(_ width: CGFloat) -> String {
    "\(Double(width).formatted(.number.precision(.fractionLength(0...1)))) pt"
}
