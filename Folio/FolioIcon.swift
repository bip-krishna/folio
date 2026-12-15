import SwiftUI

/// Keep the symbol names at the call sites so standard system menus can use
/// their native representations. Our controls share these small illustrations.
struct FolioIcon: View {
    private let name: String
    private let side: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ name: String, size: CGFloat = 22) {
        self.name = name
        self.side = size
    }

    var body: some View {
        Group {
            switch name {
            case "pencil.tip", "pencil.line", "pencil.tip.crop.circle", "pencil.tip.crop.circle.fill",
                 "pencil", "highlighter", "scribble", "paintbrush.pointed", "eraser",
                 "wand.and.stars", "lasso", "books.vertical", "square.stack.3d.up",
                 "rectangle.stack", "book.closed", "magnifyingglass", "slider.horizontal.3",
                 "circle.hexagongrid", "clock", "doc.badge.plus", "doc.text", "cloud":
                Canvas { ctx, size in
                    ctx.scaleBy(x: size.width / 64, y: size.height / 64)
                    let art = IconArt(ctx: ctx, bold: contrast == .increased)
                    art.draw(name)
                }
            default:
                symbol
            }
        }
        .frame(width: side, height: side)
        .shadow(color: FolioStyle.ink.opacity(0.21), radius: side * 0.035, x: 0, y: side * 0.055)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var symbol: some View {
        let raised: String
        let palette: [Color]
        switch name {
        case "hand.raised":
            raised = "hand.raised.fill"
            palette = [FolioStyle.color(0xB5E9FF), FolioStyle.color(0x529DE8), FolioStyle.color(0x315BA4)]
        case "link", "square.and.arrow.up", "arrow.clockwise", "arrow.up.arrow.down",
             "arrow.triangle.2.circlepath", "checkmark.icloud", "icloud.and.arrow.up", "externaldrive.fill.badge.icloud":
            raised = name
            palette = [FolioStyle.color(0x659ADF), FolioStyle.color(0x4368BB), FolioStyle.color(0x273A78)]
        case "textformat", "chart.xyaxis.line", "equal.circle", "scope":
            raised = name
            palette = [FolioStyle.color(0xAD8CEE), FolioStyle.color(0x7952BD), FolioStyle.color(0x502D80)]
        case "bookmark.fill", "sparkle", "sparkles":
            raised = name
            palette = [FolioStyle.color(0xFFBF62), FolioStyle.color(0xF6734E), FolioStyle.color(0xA83C31)]
        case "arrow.uturn.backward", "arrow.uturn.forward":
            raised = name + ".circle.fill"
            palette = [FolioStyle.color(0x8B88C5), FolioStyle.color(0x555691), FolioStyle.color(0x38385E)]
        default:
            raised = name
            palette = [FolioStyle.color(0x716B87), FolioStyle.color(0x423D5B), FolioStyle.ink]
        }
        let arrow = name == "arrow.uturn.backward" || name == "arrow.uturn.forward"
        let colors = contrast == .increased ? [FolioStyle.ink] : palette
        return Image(systemName: raised)
            .resizable().scaledToFit()
            .fontWeight(name == "plus" ? .heavy : .bold)
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottom))
            .background { if arrow { Circle().fill(.white).padding(1) } }
            .shadow(color: FolioStyle.ink.opacity(0.46), radius: 0, y: max(0.5, side * 0.042))
    }
}

/// All silhouettes use the same 64-unit drawing space, with the light to
/// the upper left. The gradient across a barrel is perpendicular to its axis.
private struct IconArt {
    var ctx: GraphicsContext
    let bold: Bool
    private let ink = FolioStyle.ink
    private let steel: [UInt32] = [0x666A8D, 0xFBFEFF, 0xCBDBEE, 0x8186A1, 0xD8E4EF]
    private let gold: [UInt32] = [0xD27A17, 0xFFF6AC, 0xFFD050, 0xE58B1D, 0xFFD163]
    private let rose: [UInt32] = [0xC94661, 0xFFCCD9, 0xFF94AE, 0xE5527F, 0xFF88AA]
    private let blue: [UInt32] = [0x3657B4, 0xB3E8FF, 0x58AEFF, 0x366BD9, 0x72A8FF]
    private let violet: [UInt32] = [0x6537B1, 0xE4CFFF, 0xB093F4, 0x7952C5, 0xBC94FF]
    private let jade: [UInt32] = [0x17766E, 0xBAFFEA, 0x6BDEC6, 0x219B8E, 0x65CFBC]

    func draw(_ name: String) {
        switch name {
        case "books.vertical": books()
        case "book.closed": notebook()
        case "rectangle.stack", "square.stack.3d.up": sheets()
        case "doc.badge.plus", "doc.text": document(add: name == "doc.badge.plus")
        case "clock": clock()
        case "magnifyingglass": magnifier()
        case "cloud": cloud()
        case "slider.horizontal.3": sliders()
        case "circle.hexagongrid": palette()
        case "lasso": lasso()
        default:
            var rotated = self
            rotated.ctx.translateBy(x: 32, y: 32)
            rotated.ctx.rotate(by: .degrees(42))
            rotated.ctx.translateBy(x: -32, y: -32)
            rotated.instrument(name)
        }
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2*r, height: 2*r))
    }

    private func path(_ points: [(CGFloat, CGFloat)], close: Bool = true) -> Path {
        var p = Path()
        for (i, v) in points.enumerated() {
            let point = CGPoint(x: v.0, y: v.1)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        if close { p.closeSubpath() }
        return p
    }

    private func line(_ p: Path, _ color: Color, _ width: CGFloat) {
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func shell(_ shape: Path, _ colors: [UInt32], alongY: Bool = false) {
        let b = shape.boundingRect
        let end = alongY ? CGPoint(x: b.minX, y: b.maxY) : CGPoint(x: b.maxX, y: b.minY)
        ctx.fill(shape, with: .linearGradient(Gradient(colors: colors.map(FolioStyle.color)),
                                              startPoint: b.origin, endPoint: end))
        line(shape, ink.opacity(bold ? 0.94 : 0.68), bold ? 3 : 1.6)
    }

    private func shine(_ x: CGFloat, _ y: CGFloat, _ length: CGFloat) {
        line(path([(x,y),(x,y+length)], close: false), .white.opacity(0.88), 2.2)
    }

    private func instrument(_ name: String) {
        switch name {
        case "eraser":
            shell(box(14, 7, 36, 50, 8), rose)
            shell(box(14, 22, 36, 26, 3), [0x5772B1, 0xEDF5FF, 0xA7D7FF, 0x5D93E3])
            shell(box(14, 38, 36, 6, 1), blue)
            shine(21, 12, 6)
        case "highlighter":
            shell(path([(23,46),(41,46),(41,57),(23,65)]), [0xFF9715,0xFFF200,0xFFBE21])
            shell(box(18, 33, 28, 17, 4), steel)
            shell(box(17, -1, 30, 42, 7), [0xCB8B00,0xFFFDA9,0xFFF134,0xEFB019,0xFFEB6C])
            shell(box(17, 30, 30, 6, 2), gold)
            shine(23, 6, 17)
        case "pencil":
            shell(path([(21, 41), (43, 41), (34, 65), (30, 65)]), [0xC78954,0xFFF8C6,0xE5A96C])
            ctx.fill(path([(27,56),(37,56),(34,66),(30,66)]), with: .color(ink))
            shell(box(21, -2, 22, 18, 5), rose)
            shell(box(21, 9, 22, 36, 2), gold)
            shell(box(21, 7, 22, 8, 1), steel)
            shine(26, 18, 21)
        case "scribble":
            shell(path([(20,43),(44,43),(35,64),(29,64)]), jade)
            shell(box(20, 0, 24, 49, 5), jade)
            shell(box(20, 9, 24, 32, 2), [0x47A89D,0xDEFFDD,0x83ECC7,0x47A89D])
            shell(box(20, 14, 24, 4, 1), jade)
            shell(box(20, 32, 24, 4, 1), jade)
        case "paintbrush.pointed":
            var tuft = Path()
            tuft.move(to: CGPoint(x: 23, y: 38))
            tuft.addCurve(to: CGPoint(x: 29, y: 66), control1: CGPoint(x: 13,y: 51), control2: CGPoint(x: 33,y: 52))
            tuft.addCurve(to: CGPoint(x: 41,y: 38), control1: CGPoint(x: 48,y: 56), control2: CGPoint(x: 48,y: 45))
            tuft.closeSubpath()
            shell(tuft, [0x3B428E,0xA5CEFF,0x8B78EE,0x542E99])
            shell(box(25, -2, 14, 40, 7), rose)
            shell(box(21, 27, 22, 14, 4), steel)
        case "wand.and.stars":
            shell(box(25, 12, 14, 54, 6), violet)
            shell(box(25, 28, 14, 7, 1), gold)
            shell(path([(32,-9),(38,5),(54,7),(42,18),(45,33),(32,25),(18,33),(21,18),(10,7),(26,5)]),
                  [0xFFFACA,0xFFDE55,0xFA8B18], alongY: true)
            line(path([(23,12),(29,11),(32,5)], close: false), .white, 2.8)
        case "pencil.tip.crop.circle", "pencil.tip.crop.circle.fill":
            let italic = name.hasSuffix(".fill")
            let nib = italic ? path([(19,33),(45,33),(43,59),(21,64)]) :
                path([(21,32),(43,32),(46,46),(32,67),(18,46)])
            shell(nib, italic ? steel : gold)
            line(path([(32,47),(32,italic ? 61 : 65)], close: false), ink, 2.4)
            ctx.fill(circle(32,46,3.8), with: .color(ink))
            shell(box(19, -1, 26, 37, 7), italic ? rose : violet)
            shell(box(18, 26, 28, 9, 2), gold)
            shine(25, 5, 16)
        default:
            let fine = name == "pencil.line"
            shell(path([(21,40),(43,40),(34,62),(30,62)]), steel)
            line(path([(32,59),(32,65)], close: false), ink, 4.5)
            shell(box(21, -2, 22, 47, 7), fine ? blue : [0x21203A,0x888AAC,0x3A4568,0x242041,0x615B8A])
            shell(box(21, 31, 22, 7, 2), fine ? steel : gold)
            shell(box(34, 3, 6, 23, 3), steel)
            shine(26, 5, 18)
        }
    }

    private func books() {
        shell(box(4, 10, 16, 46, 4), rose)
        shell(box(20, 4, 16, 52, 4), blue)
        for x in [CGFloat(6), 22] {
            ctx.fill(box(x, 17, 12, 4, 1), with: .color(.white.opacity(0.9)))
            ctx.fill(box(x, 44, 12, 3, 1), with: .color(.white.opacity(0.85)))
        }
        var book = self
        book.ctx.translateBy(x: 36, y: 15)
        book.ctx.rotate(by: .degrees(-15))
        book.shell(box(0, 0, 15, 43, 4), gold)
        book.ctx.fill(box(2, 7, 11, 4, 1), with: .color(.white))
        book.shine(4, 17, 18)
    }

    private func notebook() {
        shell(box(10, 6, 44, 52, 7), rose)
        shell(box(12, 41, 41, 13, 5), [0xC2B6BB,0xFFFCF0,0xFFFFFF], alongY: true)
        shell(box(10, 5, 44, 41, 6), [0xFFD6DE,0xFF95B1,0xE45880], alongY: true)
        shine(17, 10, 30)
        ctx.fill(box(24, 15, 22, 10, 2), with: .color(.white))
        ctx.fill(path([(36,47),(43,47),(43,60),(39,57),(36,60)]), with: .color(ink))
    }

    private func sheets() {
        for (y, colors) in [(CGFloat(25), [UInt32(0xE4D0FF),0x9166E1]), (15,[0xC5FCE8,0x46BCAA]), (5,[0xFFFADC,0xFFBD45])] {
            shell(path([(3,y+15),(32,y),(61,y+15),(61,y+19),(32,y+34),(3,y+19)]), colors, alongY: true)
            line(path([(6,y+15),(32,y+28),(58,y+15)], close: false), .white.opacity(0.85), 2.4)
        }
    }

    private func cloud() {
        var p = Path()
        p.move(to: CGPoint(x: 16, y: 51))
        p.addCurve(to: CGPoint(x: 13,y: 24), control1: CGPoint(x: -1,y: 50), control2: CGPoint(x: -2,y: 28))
        p.addCurve(to: CGPoint(x: 49,y: 23), control1: CGPoint(x: 16,y: 4), control2: CGPoint(x: 44,y: 3))
        p.addCurve(to: CGPoint(x: 48,y: 51), control1: CGPoint(x: 66,y: 23), control2: CGPoint(x: 68,y: 50))
        p.closeSubpath()
        shell(p, [0xF4FFFF,0xA0DDFF,0x6CA6F0,0x4774D9], alongY: true)
        var arc = Path()
        arc.addArc(center: CGPoint(x: 31, y: 29), radius: 13, startAngle: .degrees(202), endAngle: .degrees(286), clockwise: false)
        line(arc, .white, 4)
    }

    private func document(add: Bool) {
        shell(path([(10,4),(39,4),(53,18),(53,58),(10,58)]), [0xFFFFFF,0xDDEBFF,0xACC4EB], alongY: true)
        shell(path([(39,4),(39,18),(53,18)]), steel)
        ctx.fill(box(5, 17, 30, 20, 4), with: .color(FolioStyle.color(0xE24A61)))
        let pdf = Text("PDF").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white)
        ctx.draw(pdf, at: CGPoint(x: 20,y: 27))
        if add {
            shell(circle(49,47,13), [0x9FD4FF,0x487DE9,0x2B4DA3], alongY: true)
            line(path([(42,47),(56,47)], close: false), .white, 3.6)
            line(path([(49,40),(49,54)], close: false), .white, 3.6)
        }
    }

    private func clock() {
        shell(circle(32,32,28), violet)
        shell(circle(32,32,22), [0xE9E0FF, 0xFFFFFF], alongY: true)
        line(path([(32,17),(32,32),(43,38)], close: false), ink, 4)
        ctx.fill(circle(32,32,3.5), with: .color(FolioStyle.accent))
    }

    private func magnifier() {
        line(path([(39,39),(57,57)], close: false), ink, 11)
        line(path([(41,40),(57,56)], close: false), FolioStyle.color(0x8061C4), 7)
        shell(circle(26,26,22), blue)
        shell(circle(26,26,16), [0x98C6F2,0xF1FCFF], alongY: true)
        shine(19,19,7)
    }

    private func sliders() {
        for (y, x, colors) in [(CGFloat(13), CGFloat(20), rose), (32,44,blue), (51,27,jade)] {
            line(path([(8,y),(56,y)], close: false), ink, 5)
            shell(circle(x,y,9), colors, alongY: true)
            ctx.fill(circle(x-2,y-3,3), with: .color(.white.opacity(0.85)))
        }
    }

    private func palette() {
        for (i, colors) in [blue,violet,rose,gold,jade,steel].enumerated() {
            let angle = CGFloat(i) * .pi / 3 - .pi / 2
            shell(circle(32 + 21*cos(angle),32 + 21*sin(angle),9), colors, alongY: true)
        }
        ctx.fill(circle(32,32,7), with: .color(ink))
    }

    private func lasso() {
        let loop = Path(ellipseIn: CGRect(x: 5, y: 6, width: 54, height: 40))
        ctx.stroke(loop, with: .color(FolioStyle.color(0x6952AA)),
                   style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [6,7]))
        var tail = Path()
        tail.move(to: CGPoint(x: 39,y: 46))
        tail.addCurve(to: CGPoint(x: 14,y: 58), control1: CGPoint(x: 41,y: 57), control2: CGPoint(x: 26,y: 61))
        line(tail, ink, 5)
        shell(circle(38,45,9), violet)
    }
}
