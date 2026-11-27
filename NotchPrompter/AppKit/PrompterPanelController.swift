import AppKit
import CoreGraphics
import NotchPrompterCore
import SwiftUI

/// Lightweight metadata for displays presented in the settings UI.
public struct ScreenDescriptor: Identifiable, Equatable, Sendable {
    public let id: CGDirectDisplayID
    public let localizedName: String
    public let isBuiltIn: Bool
    public let hasNotch: Bool

    public init(id: CGDirectDisplayID, localizedName: String, isBuiltIn: Bool, hasNotch: Bool) {
        self.id = id
        self.localizedName = localizedName
        self.isBuiltIn = isBuiltIn
        self.hasNotch = hasNotch
    }
}

private final class ObserverTokenBox: @unchecked Sendable {
    var tokens: [any NSObjectProtocol] = []

    deinit {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }
}

/// Manages lifecycle, fused notch docking, drag-to-detach/snap transitions,
/// pointer-transparent glow bleed regions, and top-anchored resizing of `PrompterPanel`.
@MainActor
public final class PrompterPanelController {
    private static let glowBleed: CGFloat = OverlaySizeLimits.defaultGlowBleed

    private var panel: PrompterPanel?
    private var hostingView: PrompterHostingView<AnyView>?
    private var visualSize: CGSize = CGSize(
        width: OverlaySizeLimits.defaultWidth,
        height: OverlaySizeLimits.defaultHeight
    )
    private var customVisualFrame: CGRect?
    private var lastProgrammaticFrame: CGRect?
    private var isProgrammaticFrameChange = false
    private var snapCheckTask: Task<Void, Never>?

    private let observerBox = ObserverTokenBox()

    public private(set) var hasCustomPosition: Bool = false
    public private(set) var dockMode: NotchDockMode = .dockedToNotch
    public private(set) var currentBleedInsets: GlowBleedInsets = .zero
    public private(set) var currentNotchMetrics: NotchMetrics = .none

    public var selectedScreenID: CGDirectDisplayID?
    public var excludeFromCapture: Bool = false {
        didSet {
            panel?.setExcludeFromCapture(excludeFromCapture)
        }
    }
    public var onAvailableScreensChanged: (() -> Void)?
    public var onDockStateChanged: ((NotchDockMode, NotchMetrics, GlowBleedInsets) -> Void)?
    public var onHoverChanged: ((Bool) -> Void)?

    public init() {
        let screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.handleScreenParametersChanged()
                }
            } else {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.handleScreenParametersChanged()
                    }
                }
            }
        }
        observerBox.tokens.append(screenObserver)
        syncPlacementMetadata(forWidth: visualSize.width)
    }

    public func availableScreens() -> [ScreenDescriptor] {
        NSScreen.screens.compactMap { screen in
            guard let displayID = Self.displayID(for: screen) else { return nil }
            let geometry = Self.makeScreenGeometry(from: screen, displayID: displayID)
            return ScreenDescriptor(
                id: displayID,
                localizedName: screen.localizedName,
                isBuiltIn: geometry.isBuiltIn,
                hasNotch: NotchPlacementCalculator.hasNotch(in: geometry)
            )
        }
    }

    /// Computes current placement metadata before rendering so the initial SwiftUI pass
    /// receives accurate `dockMode`, `notchMetrics`, and `bleedInsets`.
    @discardableResult
    public func syncPlacementMetadata(
        forWidth preferredWidth: CGFloat,
        preferredHeight: CGFloat? = nil
    ) -> FusedPanelPlacement {
        visualSize.width = max(320, preferredWidth)
        if let preferredHeight {
            visualSize.height = max(64, preferredHeight)
        }
        let placement = computeTargetPlacement(for: visualSize)
        applyPlacementState(placement)
        return placement
    }

    public func show<Content: View>(
        rootView: Content,
        preferredWidth: CGFloat,
        preferredHeight: CGFloat? = nil
    ) {
        let targetWidth = max(320, preferredWidth)
        let targetHeight = max(64, preferredHeight ?? visualSize.height)
        visualSize = CGSize(width: targetWidth, height: targetHeight)
        let initialPlacement = computeTargetPlacement(for: visualSize)
        applyPlacementState(initialPlacement)

        let panel = ensurePanel(rootView: AnyView(rootView), initialFrame: initialPlacement.windowFrame)
        panel.setExcludeFromCapture(excludeFromCapture)

        if let fittedVisual = measureFittedVisualSize(forWidth: targetWidth) {
            visualSize = CGSize(
                width: targetWidth,
                height: max(targetHeight, fittedVisual.height)
            )
        }

        let finalPlacement = computeTargetPlacement(for: visualSize)
        applyPlacementState(finalPlacement)
        updateHostingInteractionRect(for: finalPlacement)
        applyProgrammaticFrame(finalPlacement.windowFrame, to: panel)

        // Never call makeKeyAndOrderFront or NSApp.activate so foreground apps keep focus.
        panel.orderFrontRegardless()
    }

    public func isScreenNotched(displayID: CGDirectDisplayID?) -> Bool {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }
        if let displayID,
           let matched = screens.first(where: { Self.displayID(for: $0) == displayID }) {
            let geometry = Self.makeScreenGeometry(from: matched, displayID: displayID)
            return NotchPlacementCalculator.hasNotch(in: geometry)
        }
        return NotchPlacementCalculator.hasNotch(in: resolvedTargetScreenGeometry())
    }

    public func updateContent<Content: View>(
        rootView: Content,
        preferredWidth: CGFloat,
        preferredHeight: CGFloat? = nil
    ) {
        let targetWidth = max(320, preferredWidth)
        let targetHeight = max(64, preferredHeight ?? visualSize.height)
        guard let hostingView else { return }
        hostingView.rootView = AnyView(rootView)
        if let fittedVisual = measureFittedVisualSize(forWidth: targetWidth) {
            updateSize(
                CGSize(
                    width: targetWidth,
                    height: max(targetHeight, fittedVisual.height)
                )
            )
        } else {
            updateSize(CGSize(width: targetWidth, height: targetHeight))
        }
    }

    public func hide() {
        snapCheckTask?.cancel()
        snapCheckTask = nil
        guard let panel else { return }
        if hasCustomPosition {
            customVisualFrame = Self.visualFrame(from: panel.frame, bleed: currentBleedInsets)
        }
        panel.orderOut(nil)
    }

    public func updateSize(_ newVisualSize: CGSize) {
        let normalizedVisual = CGSize(
            width: max(320, ceil(newVisualSize.width)),
            height: max(64, ceil(newVisualSize.height))
        )
        let widthChanged = abs(normalizedVisual.width - visualSize.width) > 0.5
        let heightChanged = abs(normalizedVisual.height - visualSize.height) > 0.5
        guard widthChanged || heightChanged else { return }

        visualSize = normalizedVisual
        guard let panel else { return }

        let placement = computeTargetPlacement(for: normalizedVisual)
        applyPlacementState(placement)
        updateHostingInteractionRect(for: placement)
        applyProgrammaticFrame(placement.windowFrame, to: panel)
    }

    public func resetToDefaultPosition() {
        snapCheckTask?.cancel()
        snapCheckTask = nil
        hasCustomPosition = false
        customVisualFrame = nil

        let geometry = resolvedTargetScreenGeometry()
        let placement = NotchPlacementCalculator.fusedDockedPlacement(
            for: geometry,
            visualSize: visualSize,
            glowBleed: Self.glowBleed
        )
        applyPlacementState(placement)
        updateHostingInteractionRect(for: placement)

        if let panel {
            applyProgrammaticFrame(placement.windowFrame, to: panel)
        }
    }

    public func setSelectedScreen(displayID: CGDirectDisplayID?) {
        selectedScreenID = displayID
        resetToDefaultPosition()
    }

    // MARK: - Private Helpers

    private func ensurePanel(rootView: AnyView, initialFrame: CGRect) -> PrompterPanel {
        if let panel, let hostingView {
            hostingView.rootView = rootView
            return panel
        }

        let newPanel = PrompterPanel(contentRect: initialFrame)
        let newHostingView = PrompterHostingView(rootView: rootView)
        newHostingView.frame = NSRect(origin: .zero, size: initialFrame.size)
        newHostingView.autoresizingMask = [.width, .height]
        newHostingView.onHoverChanged = { [weak self] hovered in
            self?.onHoverChanged?(hovered)
        }
        newPanel.contentView = newHostingView

        let moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: newPanel,
            queue: nil
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.handlePanelDidMove()
                }
            } else {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.handlePanelDidMove()
                    }
                }
            }
        }
        observerBox.tokens.append(moveObserver)

        self.panel = newPanel
        self.hostingView = newHostingView
        return newPanel
    }

    private func measureFittedVisualSize(forWidth width: CGFloat) -> CGSize? {
        guard let hostingView else { return nil }
        hostingView.layoutSubtreeIfNeeded()
        let fitted = hostingView.fittingSize
        let visualHeight = fitted.height - currentBleedInsets.top - currentBleedInsets.bottom
        guard visualHeight.isFinite, visualHeight > 1 else { return nil }
        return CGSize(width: width, height: ceil(visualHeight))
    }

    private func computeTargetPlacement(for size: CGSize) -> FusedPanelPlacement {
        if hasCustomPosition, let savedVisual = customVisualFrame {
            let screenGeometry = geometryContaining(savedVisual) ?? resolvedTargetScreenGeometry()
            let placement = NotchPlacementCalculator.detachedFloatingPlacement(
                visualCenterX: savedVisual.midX,
                visualTopY: savedVisual.maxY,
                visualSize: size,
                in: screenGeometry,
                glowBleed: Self.glowBleed
            )
            customVisualFrame = placement.visualFrame
            return placement
        }

        let targetGeometry = resolvedTargetScreenGeometry()
        return NotchPlacementCalculator.fusedDockedPlacement(
            for: targetGeometry,
            visualSize: size,
            glowBleed: Self.glowBleed
        )
    }

    private func applyPlacementState(_ placement: FusedPanelPlacement) {
        let changed = dockMode != placement.dockMode
            || currentNotchMetrics != placement.notchMetrics
            || currentBleedInsets != placement.bleedInsets

        dockMode = placement.dockMode
        currentNotchMetrics = placement.notchMetrics
        currentBleedInsets = placement.bleedInsets

        if changed {
            onDockStateChanged?(dockMode, currentNotchMetrics, currentBleedInsets)
        }
    }

    private func updateHostingInteractionRect(for placement: FusedPanelPlacement) {
        hostingView?.interactiveVisualRect = CGRect(
            x: placement.bleedInsets.left,
            y: placement.bleedInsets.bottom,
            width: placement.visualFrame.width,
            height: placement.visualFrame.height
        )
    }

    private func resolvedTargetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }

        if let selectedScreenID,
           let matched = screens.first(where: { Self.displayID(for: $0) == selectedScreenID }) {
            return matched
        }

        let geometries = screens.map { screen in
            Self.makeScreenGeometry(from: screen, displayID: Self.displayID(for: screen))
        }
        if let preferredIndex = NotchPlacementCalculator.preferredScreenIndex(from: geometries),
           screens.indices.contains(preferredIndex) {
            return screens[preferredIndex]
        }
        return NSScreen.main ?? screens[0]
    }

    private func resolvedTargetScreenGeometry() -> ScreenGeometry {
        if let screen = resolvedTargetScreen() {
            return Self.makeScreenGeometry(from: screen, displayID: Self.displayID(for: screen))
        }
        let fallbackRect = CGRect(x: 0, y: 0, width: 1440, height: 900)
        return ScreenGeometry(
            frame: fallbackRect,
            visibleFrame: fallbackRect,
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: true
        )
    }

    private func geometryContaining(_ visualRect: CGRect) -> ScreenGeometry? {
        let center = CGPoint(x: visualRect.midX, y: visualRect.midY)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            return Self.makeScreenGeometry(from: screen, displayID: Self.displayID(for: screen))
        }
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(visualRect) }) {
            return Self.makeScreenGeometry(from: screen, displayID: Self.displayID(for: screen))
        }
        return nil
    }

    private func applyProgrammaticFrame(_ frame: CGRect, to panel: PrompterPanel, animate: Bool = false) {
        lastProgrammaticFrame = frame
        isProgrammaticFrameChange = true
        defer { isProgrammaticFrameChange = false }
        panel.setFrame(frame, display: true, animate: animate)
    }

    private func handlePanelDidMove() {
        guard !isProgrammaticFrameChange, let panel else { return }
        if let last = lastProgrammaticFrame,
           abs(panel.frame.origin.x - last.origin.x) < 0.5,
           abs(panel.frame.origin.y - last.origin.y) < 0.5 {
            return
        }

        let draggedVisual = Self.visualFrame(from: panel.frame, bleed: currentBleedInsets)
        let screenGeometry = geometryContaining(draggedVisual) ?? resolvedTargetScreenGeometry()

        if dockMode == .dockedToNotch {
            let dockedPlacement = NotchPlacementCalculator.fusedDockedPlacement(
                for: screenGeometry,
                visualSize: visualSize,
                glowBleed: Self.glowBleed
            )
            let dx = draggedVisual.origin.x - dockedPlacement.visualFrame.origin.x
            let dy = draggedVisual.origin.y - dockedPlacement.visualFrame.origin.y
            if hypot(dx, dy) > 14 {
                detachFromNotch(at: draggedVisual, on: screenGeometry, panel: panel)
            }
        } else {
            hasCustomPosition = true
            customVisualFrame = draggedVisual
            let updatedTopBleed = min(Self.glowBleed, max(0, screenGeometry.frame.maxY - draggedVisual.maxY))
            let updatedBleed = GlowBleedInsets(
                top: updatedTopBleed,
                left: Self.glowBleed,
                bottom: Self.glowBleed,
                right: Self.glowBleed
            )
            if updatedBleed != currentBleedInsets {
                currentBleedInsets = updatedBleed
                let adjustedWindow = Self.expandFrame(draggedVisual, by: updatedBleed)
                hostingView?.interactiveVisualRect = CGRect(
                    x: updatedBleed.left,
                    y: updatedBleed.bottom,
                    width: draggedVisual.width,
                    height: draggedVisual.height
                )
                onDockStateChanged?(dockMode, currentNotchMetrics, currentBleedInsets)
                applyProgrammaticFrame(adjustedWindow, to: panel)
            }
        }

        scheduleSnapToNotchCheck()
    }

    private func detachFromNotch(at visualFrame: CGRect, on screenGeometry: ScreenGeometry, panel: PrompterPanel) {
        hasCustomPosition = true
        customVisualFrame = visualFrame
        dockMode = .detachedFloating
        currentNotchMetrics = NotchPlacementCalculator.notchMetrics(in: screenGeometry)

        let topBleed = min(Self.glowBleed, max(0, screenGeometry.frame.maxY - visualFrame.maxY))
        let newBleed = GlowBleedInsets(
            top: topBleed,
            left: Self.glowBleed,
            bottom: Self.glowBleed,
            right: Self.glowBleed
        )
        let bleedChanged = newBleed != currentBleedInsets
        currentBleedInsets = newBleed

        hostingView?.interactiveVisualRect = CGRect(
            x: newBleed.left,
            y: newBleed.bottom,
            width: visualFrame.width,
            height: visualFrame.height
        )
        onDockStateChanged?(dockMode, currentNotchMetrics, currentBleedInsets)

        if bleedChanged {
            let expandedWindow = Self.expandFrame(visualFrame, by: newBleed)
            applyProgrammaticFrame(expandedWindow, to: panel)
        }
    }

    private func scheduleSnapToNotchCheck() {
        snapCheckTask?.cancel()
        snapCheckTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            self?.evaluateSnapToNotchAfterDrag()
        }
    }

    private func evaluateSnapToNotchAfterDrag() {
        // Wait until user releases the mouse button before snapping back to the notch.
        if NSEvent.pressedMouseButtons != 0 {
            scheduleSnapToNotchCheck()
            return
        }
        guard let panel, hasCustomPosition else { return }
        let currentVisual = customVisualFrame ?? Self.visualFrame(from: panel.frame, bleed: currentBleedInsets)
        let screenGeometry = geometryContaining(currentVisual) ?? resolvedTargetScreenGeometry()

        guard NotchPlacementCalculator.shouldSnapToNotch(visualFrame: currentVisual, in: screenGeometry) else {
            return
        }

        hasCustomPosition = false
        customVisualFrame = nil
        let dockedPlacement = NotchPlacementCalculator.fusedDockedPlacement(
            for: screenGeometry,
            visualSize: visualSize,
            glowBleed: Self.glowBleed
        )
        applyPlacementState(dockedPlacement)
        updateHostingInteractionRect(for: dockedPlacement)
        applyProgrammaticFrame(dockedPlacement.windowFrame, to: panel, animate: true)
    }

    private func handleScreenParametersChanged() {
        onAvailableScreensChanged?()
        guard let panel else { return }
        let placement = computeTargetPlacement(for: visualSize)
        applyPlacementState(placement)
        updateHostingInteractionRect(for: placement)
        applyProgrammaticFrame(placement.windowFrame, to: panel)
    }

    private static func visualFrame(from windowFrame: CGRect, bleed: GlowBleedInsets) -> CGRect {
        CGRect(
            x: windowFrame.minX + bleed.left,
            y: windowFrame.minY + bleed.bottom,
            width: max(0, windowFrame.width - bleed.left - bleed.right),
            height: max(0, windowFrame.height - bleed.top - bleed.bottom)
        )
    }

    private static func expandFrame(_ visualFrame: CGRect, by bleed: GlowBleedInsets) -> CGRect {
        CGRect(
            x: visualFrame.minX - bleed.left,
            y: visualFrame.minY - bleed.bottom,
            width: visualFrame.width + bleed.left + bleed.right,
            height: visualFrame.height + bleed.top + bleed.bottom
        )
    }

    private static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    private static func makeScreenGeometry(from screen: NSScreen, displayID: CGDirectDisplayID?) -> ScreenGeometry {
        let isBuiltIn = displayID.map { CGDisplayIsBuiltin($0) != 0 } ?? false
        let leftArea = screen.auxiliaryTopLeftArea.flatMap { $0.isEmpty ? nil : $0 }
        let rightArea = screen.auxiliaryTopRightArea.flatMap { $0.isEmpty ? nil : $0 }
        return ScreenGeometry(
            frame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTopInset: screen.safeAreaInsets.top,
            auxiliaryTopLeftArea: leftArea,
            auxiliaryTopRightArea: rightArea,
            isBuiltIn: isBuiltIn
        )
    }
}
