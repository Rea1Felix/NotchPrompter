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

    // MARK: - Geometry Helpers

    private func resolvedDockedRadii(for rRect: CGRect) -> (shoulder: CGFloat, bottom: CGFloat) {
        let s = max(0, min(topShoulderRadius, rRect.width * 0.12, rRect.height * 0.35))
        let r = max(0, min(bottomCornerRadius, (rRect.width - 2 * s) * 0.45, max(4, rRect.height - s) * 0.5))
        return (s, r)
    }
}
