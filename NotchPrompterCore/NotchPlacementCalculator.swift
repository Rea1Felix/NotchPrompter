import Foundation
import CoreGraphics

public enum NotchPlacementCalculator {
    public static func hasNotch(in screen: ScreenGeometry) -> Bool {
        guard screen.safeAreaTopInset > 0,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else {
            return false
        }
        return right.minX > left.maxX
    }

    public static func defaultPanelFrame(
        for screen: ScreenGeometry,
        panelSize: CGSize,
        topMargin: CGFloat = 6,
        horizontalPadding: CGFloat = 12
    ) -> NotchPlacementResult {
        let width = max(0, panelSize.width)
        let height = max(0, panelSize.height)
        let visible = screen.visibleFrame

        let notched = hasNotch(in: screen)
        let anchorCenterX: CGFloat
        let anchorTopY: CGFloat

        if notched, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            anchorCenterX = (left.maxX + right.minX) / 2.0
            anchorTopY = min(screen.frame.maxY - screen.safeAreaTopInset, visible.maxY) - topMargin
        } else {
            anchorCenterX = visible.midX
            anchorTopY = visible.maxY - topMargin
        }

        let rawX = anchorCenterX - width / 2.0
        let rawY = anchorTopY - height

        let clampedX = clampCoordinate(
            rawX,
            size: width,
            rangeMin: visible.minX,
            rangeMax: visible.maxX,
            padding: horizontalPadding,
            fallbackCenter: visible.midX
        )

        let minY = visible.minY + horizontalPadding
        let maxY = anchorTopY - height
        let clampedY: CGFloat
        if minY <= maxY {
            clampedY = min(max(rawY, minY), maxY)
        } else {
            clampedY = max(visible.minY, maxY)
        }

        return NotchPlacementResult(
            panelFrame: CGRect(x: clampedX, y: clampedY, width: width, height: height),
            hasNotch: notched,
            anchorCenterX: anchorCenterX,
            anchorTopY: anchorTopY
        )
    }

    public static func resizedFrameKeepingTopAnchor(
        currentFrame: CGRect,
        newSize: CGSize,
        within visibleFrame: CGRect,
        padding: CGFloat = 12
    ) -> CGRect {
        let width = max(0, newSize.width)
        let height = max(0, newSize.height)
        let topY = currentFrame.maxY
        let centerX = currentFrame.midX

        let rawX = centerX - width / 2.0
        let rawY = topY - height

        let clampedX = clampCoordinate(
            rawX,
            size: width,
            rangeMin: visibleFrame.minX,
            rangeMax: visibleFrame.maxX,
            padding: padding,
            fallbackCenter: visibleFrame.midX
        )

        let minY = visibleFrame.minY + padding
        let maxY = visibleFrame.maxY - height
        let clampedY: CGFloat
        if minY <= maxY {
            clampedY = min(max(rawY, minY), maxY)
        } else if height <= visibleFrame.height {
            clampedY = min(max(rawY, visibleFrame.minY), maxY)
        } else {
            clampedY = visibleFrame.maxY - height
        }

        return CGRect(x: clampedX, y: clampedY, width: width, height: height)
    }

    public static func clampedFrame(
        _ frame: CGRect,
        within visibleFrame: CGRect,
        padding: CGFloat = 8
    ) -> CGRect {
        let width = max(0, frame.width)
        let height = max(0, frame.height)

        let clampedX = clampCoordinate(
            frame.origin.x,
            size: width,
            rangeMin: visibleFrame.minX,
            rangeMax: visibleFrame.maxX,
            padding: padding,
            fallbackCenter: visibleFrame.midX
        )

        let clampedY = clampCoordinate(
            frame.origin.y,
            size: height,
            rangeMin: visibleFrame.minY,
            rangeMax: visibleFrame.maxY,
            padding: padding,
            fallbackCenter: visibleFrame.midY
        )

        return CGRect(x: clampedX, y: clampedY, width: width, height: height)
    }

    public static func preferredScreenIndex(from screens: [ScreenGeometry]) -> Int? {
        guard !screens.isEmpty else { return nil }
        if let builtInNotch = screens.firstIndex(where: { $0.isBuiltIn && hasNotch(in: $0) }) {
            return builtInNotch
        }
        if let builtIn = screens.firstIndex(where: { $0.isBuiltIn }) {
            return builtIn
        }
        return 0
    }

    public static func notchMetrics(in screen: ScreenGeometry) -> NotchMetrics {
        guard hasNotch(in: screen),
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else {
            return NotchMetrics(
                hasNotch: false,
                notchWidth: 0,
                notchHeight: 0,
                notchCenterX: screen.visibleFrame.midX
            )
        }
        return NotchMetrics(
            hasNotch: true,
            notchWidth: right.minX - left.maxX,
            notchHeight: screen.safeAreaTopInset,
            notchCenterX: (left.maxX + right.minX) / 2.0
        )
    }

    public static func fusedDockedPlacement(
        for screen: ScreenGeometry,
        visualSize: CGSize,
        glowBleed: CGFloat = 56,
        topMarginWhenNoNotch: CGFloat = 8,
        horizontalPadding: CGFloat = 12
    ) -> FusedPanelPlacement {
        let metrics = notchMetrics(in: screen)
        let bleed = max(0, glowBleed)

        if metrics.hasNotch {
            let maxWidth = availableSpan(total: screen.frame.width, padding: horizontalPadding)
            let width = min(max(0, visualSize.width), maxWidth)
            let maxHeight = max(0, screen.frame.maxY - screen.visibleFrame.minY)
            let height = min(max(0, visualSize.height), maxHeight > 0 ? maxHeight : max(0, visualSize.height))

            let rawX = metrics.notchCenterX - width / 2.0
            let clampedX = clampCoordinate(
                rawX,
                size: width,
                rangeMin: screen.frame.minX,
                rangeMax: screen.frame.maxX,
                padding: horizontalPadding,
                fallbackCenter: screen.frame.midX
            )
            let visualFrame = CGRect(
                x: clampedX,
                y: screen.frame.maxY - height,
                width: width,
                height: height
            )
            let bleedInsets = GlowBleedInsets(top: 0, left: bleed, bottom: bleed, right: bleed)
            let windowFrame = expandFrame(visualFrame, by: bleedInsets)
            return FusedPanelPlacement(
                windowFrame: windowFrame,
                visualFrame: visualFrame,
                dockMode: .dockedToNotch,
                notchMetrics: metrics,
                bleedInsets: bleedInsets
            )
        } else {
            let visible = screen.visibleFrame
            let maxWidth = availableSpan(total: visible.width, padding: horizontalPadding)
            let width = min(max(0, visualSize.width), maxWidth)
            let maxHeight = max(0, visible.height - topMarginWhenNoNotch - horizontalPadding)
            let height = min(max(0, visualSize.height), maxHeight > 0 ? maxHeight : max(0, visible.height))

            let rawX = visible.midX - width / 2.0
            let clampedX = clampCoordinate(
                rawX,
                size: width,
                rangeMin: visible.minX,
                rangeMax: visible.maxX,
                padding: horizontalPadding,
                fallbackCenter: visible.midX
            )
            let visualTopY = visible.maxY - topMarginWhenNoNotch
            let rawY = visualTopY - height
            let minY = visible.minY + horizontalPadding
            let maxY = visualTopY - height
            let clampedY: CGFloat
            if minY <= maxY {
                clampedY = min(max(rawY, minY), maxY)
            } else {
                clampedY = max(visible.minY, maxY)
            }
            let visualFrame = CGRect(x: clampedX, y: clampedY, width: width, height: height)
            let topBleed = min(bleed, max(0, screen.frame.maxY - visualFrame.maxY))
            let bleedInsets = GlowBleedInsets(top: topBleed, left: bleed, bottom: bleed, right: bleed)
            let windowFrame = expandFrame(visualFrame, by: bleedInsets)
            return FusedPanelPlacement(
                windowFrame: windowFrame,
                visualFrame: visualFrame,
                dockMode: .detachedFloating,
                notchMetrics: metrics,
                bleedInsets: bleedInsets
            )
        }
    }

    public static func detachedFloatingPlacement(
        visualCenterX: CGFloat,
        visualTopY: CGFloat,
        visualSize: CGSize,
        in screen: ScreenGeometry,
        glowBleed: CGFloat = 56,
        padding: CGFloat = 8
    ) -> FusedPanelPlacement {
        let metrics = notchMetrics(in: screen)
        let bleed = max(0, glowBleed)
        let maxWidth = availableSpan(total: screen.visibleFrame.width, padding: padding)
        let maxHeight = availableSpan(total: screen.visibleFrame.height, padding: padding)
        let width = min(max(0, visualSize.width), maxWidth)
        let height = min(max(0, visualSize.height), maxHeight)

        let rawVisual = CGRect(
            x: visualCenterX - width / 2.0,
            y: visualTopY - height,
            width: width,
            height: height
        )
        let visualFrame = clampedFrame(rawVisual, within: screen.visibleFrame, padding: padding)
        let topBleed = min(bleed, max(0, screen.frame.maxY - visualFrame.maxY))
        let bleedInsets = GlowBleedInsets(top: topBleed, left: bleed, bottom: bleed, right: bleed)
        let windowFrame = expandFrame(visualFrame, by: bleedInsets)

        return FusedPanelPlacement(
            windowFrame: windowFrame,
            visualFrame: visualFrame,
            dockMode: .detachedFloating,
            notchMetrics: metrics,
            bleedInsets: bleedInsets
        )
    }

    private static func availableSpan(total: CGFloat, padding: CGFloat) -> CGFloat {
        let padded = total - padding * 2.0
        if padded > 0 {
            return padded
        }
        return max(0, total)
    }

    public static func shouldSnapToNotch(
        visualFrame: CGRect,
        in screen: ScreenGeometry,
        snapDistance: CGFloat = 28
    ) -> Bool {
        guard hasNotch(in: screen) else { return false }
        let metrics = notchMetrics(in: screen)
        let nearTop = visualFrame.maxY >= (screen.frame.maxY - screen.safeAreaTopInset - snapDistance)
        let nearCenter = abs(visualFrame.midX - metrics.notchCenterX) <= max(snapDistance * 2.5, 70)
        return nearTop && nearCenter
    }

    private static func expandFrame(_ frame: CGRect, by insets: GlowBleedInsets) -> CGRect {
        CGRect(
            x: frame.minX - insets.left,
            y: frame.minY - insets.bottom,
            width: frame.width + insets.left + insets.right,
            height: frame.height + insets.top + insets.bottom
        )
    }

    private static func clampCoordinate(
        _ rawOrigin: CGFloat,
        size: CGFloat,
        rangeMin: CGFloat,
        rangeMax: CGFloat,
        padding: CGFloat,
        fallbackCenter: CGFloat
    ) -> CGFloat {
        let paddedMin = rangeMin + padding
        let paddedMax = rangeMax - size - padding
        if paddedMin <= paddedMax {
            return min(max(rawOrigin, paddedMin), paddedMax)
        }

        let unpaddedMax = rangeMax - size
        if rangeMin <= unpaddedMax {
            return min(max(rawOrigin, rangeMin), unpaddedMax)
        }

        return fallbackCenter - size / 2.0
    }
}
