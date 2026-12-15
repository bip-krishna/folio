#if os(iOS)
import PencilKit

extension InkLineStyle {
    /// A mask keeps one editable PencilKit stroke and its original centerline.
    /// Only build it at pen-up, after PencilKit has settled the pressure samples.
    func apply(to stroke: PKStroke, width: CGFloat) -> PKStroke {
        guard self != .solid, stroke.path.count > 1, stroke.mask == nil else { return stroke }
        let size = max(1.5, width)
        let mask: UIBezierPath
        switch self {
        case .solid: return stroke
        case .dashed:
            let center = CGMutablePath()
            center.addLines(between: stroke.path.interpolatedPoints(by: .parametricStep(0.5)).map(\.location))
            let dashes = center.copy(dashingWithPhase: 0, lengths: [4 * size, 3 * size])
            mask = UIBezierPath(cgPath: dashes.copy(strokingWithWidth: size * 2, lineCap: .butt,
                                                    lineJoin: .round, miterLimit: 1))
        case .dotted:
            mask = UIBezierPath()
            for sample in stroke.path.interpolatedPoints(by: .distance(2.6 * size)) {
                let radius = min(max(sample.size.width, sample.size.height), size * 1.2) / 2
                let rect = CGRect(origin: sample.location, size: .zero).insetBy(dx: -radius, dy: -radius)
                mask.append(UIBezierPath(ovalIn: rect))
            }
        }
        guard !mask.isEmpty else { return stroke }
        var result = stroke
        result.mask = mask
        return result
    }
}
#endif
