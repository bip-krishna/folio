import SwiftUI

enum PenWidth: CGFloat, CaseIterable {
    case fine = 1.3
    case medium = 2.5
    case broad = 5

    var label: String {
        switch self {
        case .fine: "Fine"
        case .medium: "Medium"
        case .broad: "Broad"
        }
    }

    func value(for tool: Tool, tip: InkPenTip = .pen) -> CGFloat {
        let sizes: (CGFloat, CGFloat, CGFloat)
        if tool == .highlight {
            sizes = (8, 16, 28)
        } else {
            switch tip {
            case .pen: return rawValue
            case .monoline: sizes = (1.3, 2.5, 4)
            case .fountain: sizes = (1.5, 3, 6)
            case .pencil: sizes = (2.5, 5, 10)
            case .calligraphy: sizes = (5, 12, 24)
            case .crayon: sizes = (10, 20, 35)
            case .watercolor: sizes = (10, 24, 48)
            }
        }
        switch self {
        case .fine: return sizes.0
        case .medium: return sizes.1
        case .broad: return sizes.2
        }
    }

    static func range(for tool: Tool, tip: InkPenTip) -> ClosedRange<CGFloat> {
        if tool == .highlight { return 6...36 }
        switch tip {
        case .pen: return 1...10
        case .monoline: return 0.5...4
        case .fountain: return 1.5...14
        case .pencil: return 2.5...16
        case .calligraphy: return 5...40
        case .crayon: return 10...50
        case .watercolor: return 10...80
        }
    }
}

enum InkPenTip: String, CaseIterable {
    case pen, monoline, fountain, pencil, calligraphy, crayon, watercolor

    static var available: [Self] {
        if #available(iOS 26, macOS 26, *) { return allCases }
        return allCases.filter { $0 != .calligraphy }
    }

    var title: String {
        switch self {
        case .pen: "Pen"
        case .monoline: "Monoline"
        case .fountain: "Fountain"
        case .pencil: "Pencil"
        case .calligraphy: "Calligraphy"
        case .crayon: "Crayon"
        case .watercolor: "Watercolor"
        }
    }

    var symbol: String {
        switch self {
        case .pen: "pencil.tip"
        case .monoline: "pencil.line"
        case .fountain: "pencil.tip.crop.circle"
        case .pencil: "pencil"
        case .calligraphy: "pencil.tip.crop.circle.fill"
        case .crayon: "scribble"
        case .watercolor: "paintbrush.pointed"
        }
    }
}

enum InkLineStyle: String, CaseIterable {
    case solid, dashed, dotted

    var title: String { rawValue.capitalized }
}

enum InkSmoothing: String, CaseIterable {
    case off, low, medium, high

    var title: String { rawValue.capitalized }

    var weight: CGFloat {
        switch self {
        case .off: 0
        case .low: 0.18
        case .medium: 0.32
        case .high: 0.45
        }
    }
}

/// The floating inspector, the Pencil wheel and the canvas observe the same
/// settings. Changing the highlighter must not change the pen's next stroke.
struct StrokePreferences: DynamicProperty {
    @AppStorage("folio.pen.lineStyle") private var pen = InkLineStyle.solid
    @AppStorage("folio.highlight.lineStyle") private var marker = InkLineStyle.solid
    @AppStorage("folio.calligraphy.angle") var angle = 35.0
    @AppStorage("folio.calligraphy.followRoll") var followRoll = true
    @AppStorage("folio.smooth.pen") private var pressure = InkSmoothing.off
    @AppStorage("folio.smooth.monoline") private var monoline = InkSmoothing.off
    @AppStorage("folio.smooth.fountain") private var fountain = InkSmoothing.off
    @AppStorage("folio.smooth.pencil") private var pencil = InkSmoothing.off
    @AppStorage("folio.smooth.calligraphy") private var calligraphy = InkSmoothing.off
    @AppStorage("folio.smooth.crayon") private var crayon = InkSmoothing.off
    @AppStorage("folio.smooth.watercolor") private var watercolor = InkSmoothing.off
    @AppStorage("folio.smooth.marker") private var highlighter = InkSmoothing.off

    func smoothing(for tool: Tool, tip: InkPenTip) -> Binding<InkSmoothing> {
        if tool == .highlight { return $highlighter }
        switch tip {
        case .pen: return $pressure
        case .monoline: return $monoline
        case .fountain: return $fountain
        case .pencil: return $pencil
        case .calligraphy: return $calligraphy
        case .crayon: return $crayon
        case .watercolor: return $watercolor
        }
    }

    func smoothAll(_ level: InkSmoothing) {
        for tip in InkPenTip.allCases { smoothing(for: .pen, tip: tip).wrappedValue = level }
        highlighter = level
    }

    func style(for tool: Tool) -> Binding<InkLineStyle> {
        tool == .highlight ? $marker : $pen
    }
}

struct InkPreferences: DynamicProperty {
    @AppStorage("folio.pen.color") private var penColor = Pigment.graphite
    @AppStorage("folio.pen.darkColor") private var darkPenColor = Pigment.cobalt
    @AppStorage("folio.marker.color") private var markerColor = Pigment.sunflower
    @AppStorage("folio.pen.width") private var penWidth = Double(PenWidth.medium.rawValue)
    @AppStorage("folio.marker.width") private var markerWidth = Double(PenWidth.medium.value(for: .highlight))
    @AppStorage("folio.pen.tip") private var tip = InkPenTip.monoline

    #if os(iOS)
    @AppStorage("folio.pen.pressure.width") private var pressure = Double(PenWidth.medium.rawValue)
    @AppStorage("folio.pen.fountain.width") private var fountain = Double(PenWidth.medium.value(for: .pen, tip: .fountain))
    @AppStorage("folio.pen.pencil.width") private var pencil = Double(PenWidth.medium.value(for: .pen, tip: .pencil))
    @AppStorage("folio.pen.calligraphy.width") private var calligraphy = Double(PenWidth.medium.value(for: .pen, tip: .calligraphy))
    @AppStorage("folio.pen.crayon.width") private var crayon = Double(PenWidth.medium.value(for: .pen, tip: .crayon))
    @AppStorage("folio.pen.watercolor.width") private var watercolor = Double(PenWidth.medium.value(for: .pen, tip: .watercolor))

    var penTip: Binding<InkPenTip> {
        Binding(get: { InkPenTip.available.contains(tip) ? tip : .monoline }, set: { tip = $0 })
    }

    private var tipWidth: Binding<Double> {
        switch penTip.wrappedValue {
        case .pen: $pressure
        case .monoline: $penWidth
        case .fountain: $fountain
        case .pencil: $pencil
        case .calligraphy: $calligraphy
        case .crayon: $crayon
        case .watercolor: $watercolor
        }
    }
    #else
    var penTip: Binding<InkPenTip> { .constant(.pen) }
    private var tipWidth: Binding<Double> { $penWidth }
    #endif

    func pigment(for tool: Tool, darkPaper: Bool = false) -> Binding<Pigment> {
        if tool == .highlight { return $markerColor }
        return darkPaper ? $darkPenColor : $penColor
    }

    func width(for tool: Tool) -> Binding<CGFloat> {
        let stored = tool == .highlight ? $markerWidth : tipWidth
        let range = PenWidth.range(for: tool, tip: penTip.wrappedValue)
        @Sendable func clamp(_ value: CGFloat) -> CGFloat { min(range.upperBound, max(value, range.lowerBound)) }
        return Binding(get: { clamp(CGFloat(stored.wrappedValue)) },
                       set: { stored.wrappedValue = Double(clamp($0)) })
    }
}

extension Tool {
    func symbol(for penTip: InkPenTip) -> String {
        #if os(iOS)
        if self == .pen { return penTip.symbol }
        #endif
        return symbol
    }

    var isInkTool: Bool { self == .pen || self == .highlight }
    var brushName: String { self == .highlight ? "Highlighter" : "Pen" }

    var colors: [Pigment] {
        self == .highlight ? Pigment.markerColors : Pigment.penColors
    }

    var quickColors: [Pigment] {
        self == .highlight ? Pigment.markerColors : [.graphite, .snow, .cobalt, .scarlet, .rose]
    }
}
