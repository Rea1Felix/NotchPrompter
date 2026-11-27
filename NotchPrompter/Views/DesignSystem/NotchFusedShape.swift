import SwiftUI

/// Apple Dynamic Island / MacBook hardware notch-fused shape.
///
/// When `docked == true`, the top edge sits flush against the physical top bezel (`minY`),
/// flaring outward at both top corners with concave G2-continuous shoulders before
/// transitioning into convex continuous bottom corners.
///
/// When `docked == false`, it renders a standard continuous rounded rectangle.
public struct NotchFusedShape: InsettableShape, Sendable {
    public var docked: Bool
    public var topShoulderRadius: CGFloat
    public var bottomCornerRadius: CGFloat
    public var floatingCornerRadius: CGFloat
    public var insetAmount: CGFloat

    public init(
        docked: Bool,
        topShoulderRadius: CGFloat = 14,
        bottomCornerRadius: CGFloat = 24,
        floatingCornerRadius: CGFloat = 22,
        insetAmount: CGFloat = 0
    ) {
        self.docked = docked
        self.topShoulderRadius = topShoulderRadius
        self.bottomCornerRadius = bottomCornerRadius
        self.floatingCornerRadius = floatingCornerRadius
        self.insetAmount = insetAmount
    }

    public func inset(by amount: CGFloat) -> NotchFusedShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    public func path(in rect: CGRect) -> Path {
        let rRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard rRect.width > 1, rRect.height > 1 else {
            return Path()
        }

        if !docked {
            let corner = max(4, floatingCornerRadius - insetAmount)
            return RoundedRectangle(cornerRadius: corner, style: .continuous).path(in: rRect)
        }

        let (s, r) = resolvedDockedRadii(for: rRect)
        var path = Path()

        // Top bezel edge (flush with hardware screen top)
        path.move(to: CGPoint(x: rRect.minX, y: rRect.minY))
        path.addLine(to: CGPoint(x: rRect.maxX, y: rRect.minY))

        // Top-right concave shoulder flare (horizontal inward -> vertical down)
        path.addCurve(
            to: CGPoint(x: rRect.maxX - s, y: rRect.minY + s),
            control1: CGPoint(x: rRect.maxX - s * 0.60, y: rRect.minY),
            control2: CGPoint(x: rRect.maxX - s, y: rRect.minY + s * 0.40)
        )

        // Right edge down
        path.addLine(to: CGPoint(x: rRect.maxX - s, y: rRect.maxY - r))

        // Bottom-right convex continuous corner
        path.addCurve(
            to: CGPoint(x: rRect.maxX - s - r, y: rRect.maxY),
            control1: CGPoint(x: rRect.maxX - s, y: rRect.maxY - r * 0.42),
            control2: CGPoint(x: rRect.maxX - s - r * 0.42, y: rRect.maxY)
        )

        // Bottom edge left
        path.addLine(to: CGPoint(x: rRect.minX + s + r, y: rRect.maxY))

        // Bottom-left convex continuous corner
        path.addCurve(
            to: CGPoint(x: rRect.minX + s, y: rRect.maxY - r),
            control1: CGPoint(x: rRect.minX + s + r * 0.42, y: rRect.maxY),
            control2: CGPoint(x: rRect.minX + s, y: rRect.maxY - r * 0.42)
        )

        // Left edge up
        path.addLine(to: CGPoint(x: rRect.minX + s, y: rRect.minY + s))

        // Top-left concave shoulder flare (vertical up -> horizontal outward)
        path.addCurve(
            to: CGPoint(x: rRect.minX, y: rRect.minY),
            control1: CGPoint(x: rRect.minX + s, y: rRect.minY + s * 0.40),
            control2: CGPoint(x: rRect.minX + s * 0.60, y: rRect.minY)
        )

        path.closeSubpath()
        return path
    }

    /// Returns an ordered contour path (OPEN U-contour when `docked == true` so no stroke
    /// crosses the physical notch/bezel; CLOSED rounded rectangle contour when `docked == false`).
    public func glowContourPath(in rect: CGRect) -> Path {
        let rRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard rRect.width > 1, rRect.height > 1 else {
            return Path()
        }

        if !docked {
            let corner = max(4, floatingCornerRadius - insetAmount)
            return RoundedRectangle(cornerRadius: corner, style: .continuous).path(in: rRect)
        }

        let (s, r) = resolvedDockedRadii(for: rRect)
        var path = Path()

        // Start at top-left concave bezel tip; walk U-contour down, across bottom, and up right.
        path.move(to: CGPoint(x: rRect.minX, y: rRect.minY))

        // Top-left concave shoulder down
        path.addCurve(
            to: CGPoint(x: rRect.minX + s, y: rRect.minY + s),
            control1: CGPoint(x: rRect.minX + s * 0.60, y: rRect.minY),
            control2: CGPoint(x: rRect.minX + s, y: rRect.minY + s * 0.40)
        )

        // Left side down
        path.addLine(to: CGPoint(x: rRect.minX + s, y: rRect.maxY - r))

        // Bottom-left convex continuous corner
        path.addCurve(
            to: CGPoint(x: rRect.minX + s + r, y: rRect.maxY),
            control1: CGPoint(x: rRect.minX + s, y: rRect.maxY - r * 0.42),
            control2: CGPoint(x: rRect.minX + s + r * 0.42, y: rRect.maxY)
        )

        // Bottom edge right
        path.addLine(to: CGPoint(x: rRect.maxX - s - r, y: rRect.maxY))

        // Bottom-right convex continuous corner
        path.addCurve(
            to: CGPoint(x: rRect.maxX - s, y: rRect.maxY - r),
            control1: CGPoint(x: rRect.maxX - s - r * 0.42, y: rRect.maxY),
            control2: CGPoint(x: rRect.maxX - s, y: rRect.maxY - r * 0.42)
        )

        // Right side up
        path.addLine(to: CGPoint(x: rRect.maxX - s, y: rRect.minY + s))

        // Top-right concave shoulder up to bezel tip (open contour — no top closing line)
        path.addCurve(
            to: CGPoint(x: rRect.maxX, y: rRect.minY),
            control1: CGPoint(x: rRect.maxX - s, y: rRect.minY + s * 0.40),
            control2: CGPoint(x: rRect.maxX - s * 0.60, y: rRect.minY)
        )

        return path
    }

    /// Samples `count` points along `glowContourPath(in: rect)` in order (`0..<count`),
    /// along with normalized arc-length positions in `0...1`.
    public func sampleContour(in rect: CGRect, count: Int) -> [(point: CGPoint, progress: Double)] {
        guard count > 0, rect.width > 1, rect.height > 1 else {
            return []
        }

        let rRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard rRect.width > 1, rRect.height > 1 else {
            return []
        }

        let contour = glowContourPath(in: rect)
        var rawPoints = flattenPath(contour)
        guard !rawPoints.isEmpty else {
            return []
        }

        if !docked {
            rawPoints = rotateClosedLoopToTopLeftTangent(rawPoints, in: rRect)
        }

        guard rawPoints.count > 1 else {
            return [(point: rawPoints[0], progress: 0.0)]
        }

        var cumulativeLengths = [CGFloat](repeating: 0, count: rawPoints.count)
        for i in 1..<rawPoints.count {
            let dx = rawPoints[i].x - rawPoints[i - 1].x
            let dy = rawPoints[i].y - rawPoints[i - 1].y
            cumulativeLengths[i] = cumulativeLengths[i - 1] + hypot(dx, dy)
        }

        let totalLength = cumulativeLengths[rawPoints.count - 1]
        guard totalLength > 1e-5 else {
            return [(point: rawPoints[0], progress: 0.0)]
        }

        if count == 1 {
            return [(point: rawPoints[0], progress: 0.0)]
        }

        var result: [(point: CGPoint, progress: Double)] = []
        result.reserveCapacity(count)

        var segmentIndex = 0
        let lastSeg = rawPoints.count - 2

        for i in 0..<count {
            let progress = Double(i) / Double(count - 1)
            let targetDistance = CGFloat(progress) * totalLength

            while segmentIndex < lastSeg && cumulativeLengths[segmentIndex + 1] < targetDistance {
                segmentIndex += 1
            }

            let segStartDist = cumulativeLengths[segmentIndex]
            let segEndDist = cumulativeLengths[segmentIndex + 1]
            let segLen = segEndDist - segStartDist

            let point: CGPoint
            if segLen <= 1e-6 {
                point = rawPoints[segmentIndex]
            } else {
                let t = max(0, min(1, (targetDistance - segStartDist) / segLen))
                let p0 = rawPoints[segmentIndex]
                let p1 = rawPoints[segmentIndex + 1]
                point = CGPoint(
                    x: p0.x + (p1.x - p0.x) * t,
                    y: p0.y + (p1.y - p0.y) * t
                )
            }

            result.append((point: point, progress: progress))
        }

        return result
    }

    // MARK: - Geometry Helpers

    private func resolvedDockedRadii(for rRect: CGRect) -> (shoulder: CGFloat, bottom: CGFloat) {
        let s = max(0, min(topShoulderRadius, rRect.width * 0.12, rRect.height * 0.35))
        let r = max(0, min(bottomCornerRadius, (rRect.width - 2 * s) * 0.45, max(4, rRect.height - s) * 0.5))
        return (s, r)
    }

    private func flattenPath(_ path: Path) -> [CGPoint] {
        var points: [CGPoint] = []
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero

        func appendIfDistinct(_ pt: CGPoint) {
            if let last = points.last {
                if hypot(pt.x - last.x, pt.y - last.y) > 1e-4 {
                    points.append(pt)
                }
            } else {
                points.append(pt)
            }
        }

        path.forEach { element in
            switch element {
            case .move(to: let to):
                current = to
                subpathStart = to
                appendIfDistinct(to)

            case .line(to: let to):
                appendIfDistinct(to)
                current = to

            case .quadCurve(to: let to, control: let control):
                let steps = 20
                let start = current
                for step in 1...steps {
                    let t = CGFloat(step) / CGFloat(steps)
                    let u = 1 - t
                    let x = u * u * start.x + 2 * u * t * control.x + t * t * to.x
                    let y = u * u * start.y + 2 * u * t * control.y + t * t * to.y
                    appendIfDistinct(CGPoint(x: x, y: y))
                }
                current = to

            case .curve(to: let to, control1: let c1, control2: let c2):
                let steps = 28
                let start = current
                for step in 1...steps {
                    let t = CGFloat(step) / CGFloat(steps)
                    let u = 1 - t
                    let uu = u * u
                    let tt = t * t
                    let x = uu * u * start.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + tt * t * to.x
                    let y = uu * u * start.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + tt * t * to.y
                    appendIfDistinct(CGPoint(x: x, y: y))
                }
                current = to

            case .closeSubpath:
                appendIfDistinct(subpathStart)
                current = subpathStart
            }
        }

        return points
    }

    private func rotateClosedLoopToTopLeftTangent(_ rawPoints: [CGPoint], in rect: CGRect) -> [CGPoint] {
        var loop = rawPoints
        if let first = loop.first, let last = loop.last,
           loop.count > 2, hypot(first.x - last.x, first.y - last.y) < 1e-3 {
            loop.removeLast()
        }
        guard loop.count > 2 else {
            return rawPoints
        }

        // Prefer the leftmost point lying on the top edge (top-left tangent),
        // falling back to the vertex nearest the top-left corner of `rect`.
        let topEdgeIndices = loop.indices.filter { abs(loop[$0].y - rect.minY) < 0.05 }
        let startIndex: Int
        if let topLeftTangent = topEdgeIndices.min(by: { loop[$0].x < loop[$1].x }) {
            startIndex = topLeftTangent
        } else {
            startIndex = loop.indices.min(by: {
                hypot(loop[$0].x - rect.minX, loop[$0].y - rect.minY) <
                hypot(loop[$1].x - rect.minX, loop[$1].y - rect.minY)
            }) ?? 0
        }

        var rotated = Array(loop[startIndex...]) + Array(loop[..<startIndex])
        if let first = rotated.first {
            rotated.append(first)
        }
        return rotated
    }
}
