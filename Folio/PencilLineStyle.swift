#if os(iOS)
import PencilKit

extension PKStroke {
    /// Smooth small deviations perpendicular to the writing direction. Never
    /// move endpoints, sharp corners, or the flat nib's pressure and angle.
    func stabilized(_ level: InkSmoothing) -> PKStroke {
        guard level != .off, path.count > 2, mask == nil else { return self }
        var points = Array(path)
        for i in 1..<(path.count - 1) {
            let a = path[i - 1].location
            let point = path[i]
            let b = point.location
            let c = path[i + 1].location
            let dx = c.x - a.x, dy = c.y - a.y
            let square = dx * dx + dy * dy
            guard square > 0.01 else { continue }
            let dot = (b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y)
            guard dot > 0 else { continue }
            let t = ((b.x - a.x) * dx + (b.y - a.y) * dy) / square
            let offset = CGPoint(x: a.x + t * dx - b.x, y: a.y + t * dy - b.y)
            let distance = hypot(offset.x, offset.y)
            guard distance > 0.001, distance < 1.5 else { continue }
            let location = CGPoint(x: b.x + offset.x * level.weight, y: b.y + offset.y * level.weight)
            points[i] = point.moving(to: location)
        }
        var result = self
        result.path = PKStrokePath(controlPoints: points, creationDate: path.creationDate)
        return result
    }
}

private extension PKStrokePoint {
    func moving(to point: CGPoint) -> PKStrokePoint {
        if #available(iOS 27, *), lateralJitter != 0 {
            return PKStrokePoint(location: point, timeOffset: timeOffset, size: size, opacity: opacity,
                                 force: force, azimuth: azimuth, altitude: altitude, secondaryScale: secondaryScale,
                                 threshold: threshold, lateralJitter: lateralJitter)
        }
        if #available(iOS 26, *) {
            return PKStrokePoint(location: point, timeOffset: timeOffset, size: size, opacity: opacity,
                                 force: force, azimuth: azimuth, altitude: altitude,
                                 secondaryScale: secondaryScale, threshold: threshold)
        }
        return PKStrokePoint(location: point, timeOffset: timeOffset, size: size, opacity: opacity,
                             force: force, azimuth: azimuth, altitude: altitude, secondaryScale: secondaryScale)
    }
}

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
