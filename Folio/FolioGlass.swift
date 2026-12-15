import SwiftUI

/// A warm, lightly lit desktop behind the navigation surfaces. The actual
/// paper and PDF views remain opaque and use their own drawing colors.
struct FolioBackdrop: View {
    var grid: CGFloat? = nil
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            FolioStyle.cream
            if !opaque && contrast == .standard {
                GeometryReader { area in
                    let reach = max(240, min(720, area.size.width * 0.76))
                    RadialGradient(colors: [FolioStyle.blush.opacity(0.56), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: reach)
                    RadialGradient(colors: [FolioStyle.sky.opacity(0.55), .clear],
                                   center: .topTrailing, startRadius: 0, endRadius: reach * 0.88)
                    RadialGradient(colors: [FolioStyle.lavender.opacity(0.32), .clear],
                                   center: .bottomTrailing, startRadius: 0, endRadius: reach)
                }
            }
            if let grid { FolioGrid(spacing: grid).opacity(0.7) }
        }
        .ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
    }
}

extension View {
    /// Only the outer control group receives a refracting surface. Its
    /// selection, icons and paper swatches use solid relief within it.
    func folioGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, tint: tint, interactive: interactive))
    }

    @ViewBuilder
    func folioGlassGroup() -> some View {
        if #available(iOS 26, macOS 26, *) {
            GlassEffectContainer(spacing: 1) { self }
        } else {
            self
        }
    }

    func folioRelief<S: InsettableShape>(_ shape: S, color: Color, selected: Bool = false) -> some View {
        background { Relief(shape: shape, color: color, selected: selected) }
    }
}

private struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        Group {
            if opaque || contrast == .increased {
                content.background(tint ?? FolioStyle.sheet, in: shape)
            } else if #available(iOS 26, macOS 26, *) {
                content.glassEffect(.regular.tint(tint?.opacity(0.65)).interactive(interactive && !still), in: shape)
            } else {
                content.background(.regularMaterial, in: shape)
                    .background((tint ?? FolioStyle.sheet).opacity(0.8), in: shape)
                    .shadow(color: FolioStyle.ink.opacity(0.13), radius: 5, y: 3)
            }
        }
        .overlay {
            if opaque || contrast == .increased {
                shape.strokeBorder(FolioStyle.ink.opacity(contrast == .increased ? 0.76 : 0.34), lineWidth: 1)
                    .allowsHitTesting(false)
            } else {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.38),
                    FolioStyle.ink.opacity(0.14)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }
}

private struct Relief<S: InsettableShape>: View {
    let shape: S
    let color: Color
    let selected: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        shape.fill(color)
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(0.54), .white.opacity(0.06),
                                                    .clear, FolioStyle.ink.opacity(0.095)],
                                          startPoint: .top, endPoint: .bottom))
                shape.strokeBorder(LinearGradient(colors: [.white, .white.opacity(0.24),
                                                           FolioStyle.ink.opacity(0.18)],
                                                  startPoint: .top, endPoint: .bottom), lineWidth: 1.25)
                if selected || contrast == .increased {
                    shape.strokeBorder(FolioStyle.ink.opacity(contrast == .increased ? 0.8 : 0.38),
                                       lineWidth: selected ? 1.25 : 0.8)
                }
            }
            .shadow(color: FolioStyle.ink.opacity(selected ? 0.16 : 0.10), radius: 2, y: 1.5)
            .allowsHitTesting(false)
    }
}

struct FolioAction: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundStyle(FolioStyle.ink)
            .padding(.horizontal, 15).frame(minHeight: 40)
            .folioGlass(Capsule(), tint: tint, interactive: true)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// A light touch response inside a glass group, without introducing a gesture
/// recognizer that competes with writing, scrolling or a menu's long press.
struct FolioPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed && !still ? 0.95 : 1)
            .animation(still || configuration.isPressed ? nil : .smooth(duration: 0.22),
                       value: configuration.isPressed)
    }
}
