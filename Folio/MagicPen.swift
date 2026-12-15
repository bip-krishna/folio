import SwiftUI

struct MagicPreview: Identifiable {
    let id = UUID()
    let date: Date
    let selection: MagicSelection
    let correction: MagicCorrection?
    let edits: [(before: Leaf, after: Leaf)]
    let pageID: UUID?
    let region: CGRect
}

/// The trace is a temporary selection gesture, never a notebook mark.
struct MagicLoop: View {
    let scale: CGFloat
    let pencilOnly: Bool
    let origin: CGPoint
    let region: CGRect?
    let begin: () -> Void
    let select: ([CGPoint]) -> Void
    @State private var trace: [CGPoint] = []

    var body: some View {
        Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            let outline: Path
            if !trace.isEmpty {
                outline = Path(MagicSelection.outline(trace))
                context.fill(outline, with: .color(FolioStyle.lavender.opacity(0.23)), style: FillStyle(eoFill: true))
            } else if let region, !region.isNull, !region.isInfinite {
                let local = region.offsetBy(dx: -origin.x, dy: -origin.y)
                outline = Path(roundedRect: local, cornerRadius: 10 / scale)
            } else { return }
            context.stroke(outline, with: .color(.purple.opacity(0.8)),
                           style: StrokeStyle(lineWidth: 1.6 / scale, lineCap: .round, dash: [5 / scale, 5 / scale]))
        }
        .contentShape(Rectangle())
        .overlay {
            InkInput(pencilOnly: pencilOnly, move: { samples in
                if trace.isEmpty { begin() }
                for sample in samples {
                    let point = sample.pagePoint(scale: 1 / scale)
                    if let last = trace.last, hypot(last.x - point.x, last.y - point.y) * scale < 2 { continue }
                    trace.append(point)
                }
            }, finish: { accepted in
                if accepted && !trace.isEmpty {
                    select(trace.map { CGPoint(x: $0.x + origin.x, y: $0.y + origin.y) })
                }
                trace.removeAll(keepingCapacity: true)
            })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Circle ink with Magic Pen")
        .accessibilityIdentifier("magicCanvas")
    }
}

struct MagicControls: View {
    let preview: MagicPreview?
    let analyzing: Bool
    @Binding var original: Bool
    let apply: () -> Void
    let clear: () -> Void
    @State private var wantsAdvice = false
    @State private var advice: MagicAdvice?

    var body: some View {
        VStack(spacing: 6) {
            if let preview, !preview.selection.isEmpty {
                ViewThatFits(in: .horizontal) {
                    buttons(preview, full: true).fixedSize(horizontal: true, vertical: false)
                    buttons(preview, full: false)
                }
                if wantsAdvice {
                    if let advice {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(advice.title).fontWeight(.semibold).foregroundStyle(FolioStyle.accent)
                            Text(verbatim: advice.text).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: 460, alignment: .leading)
                        .padding(.horizontal, 6).padding(.bottom, 4)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("magicAdvice")
                    } else {
                        ProgressView("Thinking on this device…").controlSize(.small)
                    }
                }
            } else if analyzing {
                ProgressView("Checking ink…").controlSize(.small)
            } else {
                Label(preview == nil ? "Circle ink or drag a box around it" : "Try circling the entire shape or table",
                      systemImage: "wand.and.stars")
                    .padding(.vertical, 6)
            }
        }
        .font(.system(.subheadline, design: .rounded).weight(.medium))
        .foregroundStyle(FolioStyle.ink)
        .padding(.horizontal, 10).padding(.vertical, 3)
        .background(FolioStyle.lavender.opacity(0.82), in: RoundedRectangle(cornerRadius: 19))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(FolioStyle.ink.opacity(0.14)) }
        .padding(.horizontal, 8).padding(.bottom, 6)
        .task(id: wantsAdvice) {
            guard wantsAdvice, advice == nil, let preview else { return }
            let result = await MagicAdvice.suggest(preview.selection, correction: preview.correction)
            if !Task.isCancelled { advice = result }
        }
    }

    private func buttons(_ preview: MagicPreview, full: Bool) -> some View {
        HStack(spacing: 6) {
            Text(preview.correction?.kind.title ?? "Selected notes")
                .fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityIdentifier("magicResult")
            if !preview.edits.isEmpty {
                Button { original.toggle() } label: {
                    icon(original ? "Preview" : "Original", original ? "eye" : "eye.slash", full: full)
                }
                .accessibilityIdentifier("magicCompare")
            }
            Button { wantsAdvice.toggle() } label: {
                icon(wantsAdvice ? "Hide tip" : "Suggest", "sparkles", full: full)
            }
            .accessibilityIdentifier("magicSuggest")
            if !preview.edits.isEmpty {
                Button(action: apply) {
                    icon("Apply", "checkmark", full: full)
                        .background(FolioStyle.mint, in: Capsule())
                }
                .accessibilityIdentifier("magicApply")
            }
            Button(action: clear) { icon("Cancel", "xmark", full: false) }
                .accessibilityIdentifier("magicCancel")
                .keyboardShortcut(.cancelAction)
        }
        .buttonStyle(.plain)
    }

    private func icon(_ title: String, _ symbol: String, full: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            if full { Text(title) }
        }
        .padding(.horizontal, full ? 9 : 0)
        .frame(minWidth: 42, minHeight: 40)
        .contentShape(Rectangle())
        .accessibilityLabel(title)
    }
}
