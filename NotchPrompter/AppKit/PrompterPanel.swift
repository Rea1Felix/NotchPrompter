import AppKit
import CoreGraphics
import SwiftUI

/// Non-activating hosting view that allows single-click button interactions,
/// restricts hit-testing to the visible card (letting clicks pass through the outer glow bleed),
/// and tracks pointer hover even while another application is frontmost.
@MainActor
public final class PrompterHostingView<Content: View>: NSHostingView<Content> {
    /// Visual card bounds in unflipped AppKit superview coordinates (`x: bleed.left, y: bleed.bottom`).
    public var interactiveVisualRect: CGRect = .zero {
        didSet {
            guard interactiveVisualRect != oldValue else { return }
            updateTrackingAreas()
        }
    }

    public var onHoverChanged: (@MainActor (Bool) -> Void)?

    private var visualTrackingArea: NSTrackingArea?
    private var currentTrackingRect: CGRect = .zero

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        if !interactiveVisualRect.isEmpty && !interactiveVisualRect.contains(point) {
            return nil
        }
        return super.hitTest(point)
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()

        let targetRect: CGRect
        if interactiveVisualRect.isEmpty {
            targetRect = bounds
        } else if let superview {
            targetRect = superview.convert(interactiveVisualRect, to: self)
        } else {
            // Convert unflipped AppKit rect into NSHostingView's flipped bounds.
            targetRect = CGRect(
                x: interactiveVisualRect.minX,
                y: bounds.height - interactiveVisualRect.maxY,
                width: interactiveVisualRect.width,
                height: interactiveVisualRect.height
            )
        }

        if targetRect == currentTrackingRect, visualTrackingArea != nil {
            return
        }

        if let visualTrackingArea {
            removeTrackingArea(visualTrackingArea)
            self.visualTrackingArea = nil
        }

        guard !targetRect.isEmpty else {
            currentTrackingRect = .zero
            return
        }

        currentTrackingRect = targetRect
        let area = NSTrackingArea(
            rect: targetRect,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        visualTrackingArea = area
    }

    public override func mouseEntered(with event: NSEvent) {
        if event.trackingArea == visualTrackingArea {
            onHoverChanged?(true)
        }
        super.mouseEntered(with: event)
    }

    public override func mouseExited(with event: NSEvent) {
        if event.trackingArea == visualTrackingArea {
            let localPoint = convert(event.locationInWindow, from: nil)
            if currentTrackingRect.isEmpty || !currentTrackingRect.insetBy(dx: 2, dy: 2).contains(localPoint) {
                onHoverChanged?(false)
            }
        }
        super.mouseExited(with: event)
    }
}

/// Floating borderless non-activating panel anchored seamlessly beneath the MacBook notch.
/// Preserves foreground focus in meeting/presentation apps while allowing clicks and drag repositioning.
@MainActor
public final class PrompterPanel: NSPanel {
    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = true
        sharingType = .readOnly
        isReleasedWhenClosed = false
        animationBehavior = .none
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
    }

    public override var canBecomeKey: Bool {
        false
    }

    public override var canBecomeMain: Bool {
        false
    }

    /// Auxiliary screen-capture toggle. Not honored by every capture stack,
    /// so users should still hide the overlay via hotkey before full-desktop sharing.
    public func setExcludeFromCapture(_ exclude: Bool) {
        sharingType = exclude ? .none : .readOnly
    }
}
