//
//  LiquidGlassParameterSlider.swift
//  NotchPrompter
//
//  Bespoke Metal refractive Liquid-Glass parameter sliders tailored to typography,
//  window dimensions, and prismatic glow controls with zero audio-equalizer styling.
//

import SwiftUI
#if canImport(CoreText)
import CoreText
#endif

// MARK: - Public Parameter Kind

public enum LiquidGlassSliderKind: Equatable, Sendable {
    case fontSize
    case primaryTextWidth
    case panelWidth
    case panelHeight
    case glowIntensity
}

// MARK: - Responsive Geometry & Physics Spec

private struct SliderSpec: Sendable {
    let totalWidth: CGFloat
    let trackHeight: CGFloat = 32.0
    let trackRadius: CGFloat = 16.0
    let effectPadX: CGFloat = 20.0
    let effectPadY: CGFloat = 12.0
    let layoutHeight: CGFloat = 42.0
    let maxSampleOffset = CGSize(width: 24.0, height: 24.0)

    let thumbRestSize: Double = 30.0
    let thumbPressW: Double = 31.88
    let thumbPressH: Double = 28.50
    let velocityBaseW: Double = 31.82
    let velocityBaseH: Double = 28.47
    let maxThumbW: Double = 42.75
    let minThumbH: Double = 24.38
    let speedNormDenom: Double = 650.0

    let followRate: Double = 21.0
    let velocitySmoothRate: Double = 24.0
    let morphRate: Double = 22.0
    let energyAttackRate: Double = 16.5
    let energyDecayRate: Double = 7.5

    let tooltipEnterDuration: Double = 0.183
    let tooltipLingerDuration: Double = 0.700
    let tooltipExitDuration: Double = 0.200
    let tooltipTravelY: Double = 8.0

    let slotCount: Int
    let slotStartX: Double
    let slotPitch: Double
    let travelMin: Double
    let travelMax: Double
    let travelSpan: Double

    init(totalWidth: CGFloat) {
        let clampedW = max(180.0, totalWidth)
        self.totalWidth = clampedW
        let tMin = thumbRestSize * 0.5 + 2.0 // concentric 2pt inset inside 18pt end-cap
        let tMax = max(tMin + 24.0, Double(clampedW) - tMin)
        self.travelMin = tMin
        self.travelMax = tMax
        self.travelSpan = tMax - tMin

        let usable = max(80.0, Double(clampedW) - 24.0)
        let count = max(12, min(28, Int((usable / 13.5).rounded()) + 1))
        self.slotCount = count
        self.slotStartX = 12.0
        self.slotPitch = usable / Double(max(1, count - 1))
    }

    var scaleFactor: Double {
        thumbRestSize / 80.0
    }

    var canvasWidth: CGFloat {
        totalWidth + effectPadX * 2.0
    }

    var canvasHeight: CGFloat {
        trackHeight + effectPadY * 2.0
    }

    var velocitySlopeW: Double {
        (maxThumbW - velocityBaseW) / speedNormDenom
    }

    var velocitySlopeH: Double {
        (velocityBaseH - minThumbH) / speedNormDenom
    }

    func slotX(at index: Int) -> Double {
        slotStartX + Double(index) * slotPitch
    }

    func trackX(forNorm norm: Double) -> Double {
        let n = min(1.0, max(0.0, norm))
        return travelMin + n * travelSpan
    }

    func norm(forTrackX x: Double) -> Double {
        let clamped = min(travelMax, max(travelMin, x))
        return (clamped - travelMin) / max(1.0, travelSpan)
    }

    func targetThumbDimensions(isDragging: Bool, speed: Double) -> (width: Double, height: Double) {
        guard isDragging else {
            return (thumbRestSize, thumbRestSize)
        }
        let w = min(maxThumbW, velocityBaseW + velocitySlopeW * speed)
        let h = max(minThumbH, velocityBaseH - velocitySlopeH * speed)
        return (w, h)
    }
}

// MARK: - Immutable Render Snapshot

private enum SparkleGlyphTier: Equatable, Sendable {
    case off
    case subtle
    case radiant
}

private struct ParameterSliderSnapshot: Sendable {
    let norm: Double
    let thumbCenterX: Double
    let thumbW: Double
    let thumbH: Double
    let speedNorm: Double
    let scaleFactor: Double
    let motionEnergy: Double
    let slotEnergies: [Double]
    let slotMotion: [Double]
    let elapsed: Double
    let tooltipOpacity: Double
    let tooltipOffsetY: Double
}

private enum TooltipPhase: Equatable {
    case hidden
    case entering(startTime: TimeInterval, fromProgress: Double)
    case visible
    case lingering(releaseTime: TimeInterval)
    case exiting(startTime: TimeInterval)
}

// MARK: - Frame-Rate Independent Physics Engine

@MainActor
private final class ParameterSliderPhysicsEngine {
    var spec: SliderSpec
    var reduceMotion: Bool = false

    private(set) var isDragging: Bool = false
    private(set) var targetX: Double
    private(set) var thumbCenterX: Double
    private(set) var vx: Double = 0.0
    private(set) var pressAmount: Double = 0.0
    private(set) var thumbW: Double
    private(set) var thumbH: Double
    private(set) var dragMotionEnergy: Double = 0.0
    private(set) var slotEnergies: [Double]
    private(set) var tooltipPhase: TooltipPhase = .hidden
    private(set) var tooltipOpacity: Double = 0.0
    private(set) var tooltipOffsetY: Double

    var settledScheduled: Bool = false

    private var currentNorm: Double
    private var grabOffset: Double = 0.0
    private var lastStepTime: TimeInterval?
    private let originTime: TimeInterval = Date().timeIntervalSinceReferenceDate

    init(initialNorm: Double, spec: SliderSpec) {
        let n = min(1.0, max(0.0, initialNorm))
        self.spec = spec
        self.currentNorm = n
        let initialX = spec.trackX(forNorm: n)
        self.targetX = initialX
        self.thumbCenterX = initialX
        self.thumbW = spec.thumbRestSize
        self.thumbH = spec.thumbRestSize
        self.tooltipOffsetY = spec.tooltipTravelY
        self.slotEnergies = Self.steadySlotEnergies(norm: n, thumbCenterX: initialX, spec: spec)
    }

    var isEffectivelySettled: Bool {
        if isDragging { return false }
        if tooltipPhase != .hidden { return false }
        let clampedTarget = min(spec.travelMax, max(spec.travelMin, targetX))
        if abs(thumbCenterX - clampedTarget) >= 0.05 { return false }
        if abs(vx) >= 0.5 { return false }
        if pressAmount >= 0.002 { return false }
        if dragMotionEnergy >= 0.002 { return false }

        let steady = Self.steadySlotEnergies(norm: currentNorm, thumbCenterX: thumbCenterX, spec: spec)
        for i in 0..<min(slotEnergies.count, steady.count) {
            if abs(slotEnergies[i] - steady[i]) >= 0.004 {
                return false
            }
        }
        return true
    }

    func updateGeometryIfNeeded(_ newSpec: SliderSpec) {
        guard abs(newSpec.totalWidth - spec.totalWidth) > 0.25 || newSpec.slotCount != spec.slotCount else {
            return
        }
        let targetNorm = spec.norm(forTrackX: targetX)
        let posNorm = spec.norm(forTrackX: thumbCenterX)
        spec = newSpec
        targetX = newSpec.trackX(forNorm: targetNorm)
        thumbCenterX = newSpec.trackX(forNorm: posNorm)
        if slotEnergies.count != newSpec.slotCount {
            slotEnergies = Self.steadySlotEnergies(norm: currentNorm, thumbCenterX: thumbCenterX, spec: newSpec)
        }
    }

    func syncExternalNorm(_ externalNorm: Double) {
        guard !isDragging else { return }
        let clamped = min(1.0, max(0.0, externalNorm))
        let desiredX = spec.trackX(forNorm: clamped)
        if abs(desiredX - targetX) > 0.25 {
            targetX = desiredX
            currentNorm = clamped
            if reduceMotion {
                thumbCenterX = desiredX
                slotEnergies = Self.steadySlotEnergies(norm: clamped, thumbCenterX: thumbCenterX, spec: spec)
            }
        }
    }

    func beginDrag(trackLocalX pointerX: Double, at now: TimeInterval) {
        isDragging = true
        settledScheduled = false
        let deltaFromThumb = pointerX - thumbCenterX
        if abs(deltaFromThumb) <= thumbW * 0.60 {
            grabOffset = deltaFromThumb
        } else {
            grabOffset = 0.0
            targetX = min(spec.travelMax, max(spec.travelMin, pointerX))
        }
        let currentProgress = tooltipOpacity
        tooltipPhase = .entering(startTime: now, fromProgress: currentProgress)

        if reduceMotion {
            tooltipPhase = .visible
            tooltipOpacity = 1.0
            tooltipOffsetY = 0.0
            thumbCenterX = targetX
            currentNorm = spec.norm(forTrackX: thumbCenterX)
            slotEnergies = Self.steadySlotEnergies(norm: currentNorm, thumbCenterX: thumbCenterX, spec: spec)
        }
    }

    func updateDrag(trackLocalX pointerX: Double, at now: TimeInterval) -> Double {
        if !isDragging {
            beginDrag(trackLocalX: pointerX, at: now)
        }
        let desired = pointerX - grabOffset
        targetX = min(spec.travelMax, max(spec.travelMin, desired))
        if reduceMotion {
            thumbCenterX = targetX
            vx = 0.0
            currentNorm = spec.norm(forTrackX: thumbCenterX)
            thumbW = spec.thumbRestSize
            thumbH = spec.thumbRestSize
            slotEnergies = Self.steadySlotEnergies(norm: currentNorm, thumbCenterX: thumbCenterX, spec: spec)
        }
        return spec.norm(forTrackX: targetX)
    }

    func endDrag(finalSnappedNorm: Double, at now: TimeInterval) {
        guard isDragging else { return }
        isDragging = false
        grabOffset = 0.0
        targetX = spec.trackX(forNorm: finalSnappedNorm)
        tooltipPhase = .lingering(releaseTime: now)
        if reduceMotion {
            thumbCenterX = targetX
            currentNorm = finalSnappedNorm
            vx = 0.0
            thumbW = spec.thumbRestSize
            thumbH = spec.thumbRestSize
            slotEnergies = Self.steadySlotEnergies(norm: currentNorm, thumbCenterX: thumbCenterX, spec: spec)
        }
    }

    func snapForAccessibility(norm: Double) {
        let clamped = min(1.0, max(0.0, norm))
        currentNorm = clamped
        targetX = spec.trackX(forNorm: clamped)
        if reduceMotion {
            thumbCenterX = targetX
            slotEnergies = Self.steadySlotEnergies(norm: clamped, thumbCenterX: thumbCenterX, spec: spec)
        }
    }

    func step(at now: TimeInterval) {
        let dt: Double
        if let last = lastStepTime {
            let rawDt = now - last
            if rawDt <= 0.0 {
                updateTooltip(at: now)
                return
            }
            dt = min(rawDt, 0.05)
        } else {
            dt = 1.0 / 60.0
        }
        lastStepTime = now

        if reduceMotion {
            thumbCenterX = min(spec.travelMax, max(spec.travelMin, targetX))
            vx = 0.0
            currentNorm = spec.norm(forTrackX: thumbCenterX)
            thumbW = spec.thumbRestSize
            thumbH = spec.thumbRestSize
            dragMotionEnergy = 0.0
            slotEnergies = Self.steadySlotEnergies(norm: currentNorm, thumbCenterX: thumbCenterX, spec: spec)
            updateTooltip(at: now)
            return
        }

        // 1. Exponential follow + smoothed velocity
        let prevX = thumbCenterX
        let clampedTarget = min(spec.travelMax, max(spec.travelMin, targetX))
        let kFollow = 1.0 - exp(-spec.followRate * dt)
        thumbCenterX += (clampedTarget - thumbCenterX) * kFollow
        thumbCenterX = min(spec.travelMax, max(spec.travelMin, thumbCenterX))

        let instantVx = (thumbCenterX - prevX) / max(dt, 1e-4)
        let kVel = 1.0 - exp(-spec.velocitySmoothRate * dt)
        vx += (instantVx - vx) * kVel
        currentNorm = spec.norm(forTrackX: thumbCenterX)

        // 2. Two-tier elastic squash & stretch
        let targetPress = isDragging ? 1.0 : 0.0
        let kMorph = 1.0 - exp(-spec.morphRate * dt)
        pressAmount += (targetPress - pressAmount) * kMorph
        let dragDims = spec.targetThumbDimensions(isDragging: true, speed: abs(vx))
        thumbW = spec.thumbRestSize + pressAmount * (dragDims.width - spec.thumbRestSize)
        thumbH = spec.thumbRestSize + pressAmount * (dragDims.height - spec.thumbRestSize)

        // 3. Tactile drag glow energy & slot wake/settle envelopes
        let targetMotionEnergy = isDragging ? 1.0 : 0.0
        let energyRate = (targetMotionEnergy > dragMotionEnergy) ? spec.energyAttackRate : spec.energyDecayRate
        let kEnergy = 1.0 - exp(-energyRate * dt)
        dragMotionEnergy += (targetMotionEnergy - dragMotionEnergy) * kEnergy

        let kSlotAttack = 1.0 - exp(-spec.energyAttackRate * dt)
        let kSlotDecay = 1.0 - exp(-spec.energyDecayRate * dt)
        let targets = Self.steadySlotEnergies(norm: currentNorm, thumbCenterX: thumbCenterX, spec: spec)
        for i in 0..<min(slotEnergies.count, targets.count) {
            let kSlot = (targets[i] > slotEnergies[i]) ? kSlotAttack : kSlotDecay
            slotEnergies[i] += (targets[i] - slotEnergies[i]) * kSlot
        }

        // 4. Unified tooltip choreography
        updateTooltip(at: now)
    }

    func makeSnapshot(at now: TimeInterval, kind: LiquidGlassSliderKind) -> ParameterSliderSnapshot {
        let elapsed = max(0.0, now - originTime)
        let speedNorm = min(1.0, abs(vx) / spec.speedNormDenom)
        let slotMotion = Self.computeSlotMotion(
            slotCount: spec.slotCount,
            spec: spec,
            thumbCenterX: thumbCenterX,
            motionEnergy: dragMotionEnergy,
            elapsed: elapsed,
            kind: kind
        )
        return ParameterSliderSnapshot(
            norm: currentNorm,
            thumbCenterX: thumbCenterX,
            thumbW: thumbW,
            thumbH: thumbH,
            speedNorm: speedNorm,
            scaleFactor: spec.scaleFactor,
            motionEnergy: dragMotionEnergy,
            slotEnergies: slotEnergies,
            slotMotion: slotMotion,
            elapsed: elapsed,
            tooltipOpacity: tooltipOpacity,
            tooltipOffsetY: tooltipOffsetY
        )
    }

    func makeManualSnapshot(
        norm: Double,
        speedNorm: Double,
        showTooltip: Bool,
        kind: LiquidGlassSliderKind
    ) -> ParameterSliderSnapshot {
        let clampedNorm = min(1.0, max(0.0, norm))
        let clampedSpeed = min(1.0, max(0.0, speedNorm))
        let x = spec.trackX(forNorm: clampedNorm)
        let dims = spec.targetThumbDimensions(isDragging: true, speed: clampedSpeed * spec.speedNormDenom)
        let energies = Self.steadySlotEnergies(norm: clampedNorm, thumbCenterX: x, spec: spec)
        let motion = Self.computeSlotMotion(
            slotCount: spec.slotCount,
            spec: spec,
            thumbCenterX: x,
            motionEnergy: max(0.35, clampedSpeed),
            elapsed: 0.42,
            kind: kind
        )
        return ParameterSliderSnapshot(
            norm: clampedNorm,
            thumbCenterX: x,
            thumbW: dims.width,
            thumbH: dims.height,
            speedNorm: clampedSpeed,
            scaleFactor: spec.scaleFactor,
            motionEnergy: max(0.35, clampedSpeed),
            slotEnergies: energies,
            slotMotion: motion,
            elapsed: 0.42,
            tooltipOpacity: showTooltip ? 1.0 : 0.0,
            tooltipOffsetY: showTooltip ? 0.0 : spec.tooltipTravelY
        )
    }

    private func updateTooltip(at now: TimeInterval) {
        switch tooltipPhase {
        case .hidden:
            tooltipOpacity = 0.0
            tooltipOffsetY = spec.tooltipTravelY

        case let .entering(startTime, fromProgress):
            if reduceMotion {
                tooltipPhase = .visible
                tooltipOpacity = 1.0
                tooltipOffsetY = 0.0
                return
            }
            let raw = (now - startTime) / spec.tooltipEnterDuration
            let u = min(1.0, max(0.0, raw))
            let eased = 1.0 - pow(1.0 - u, 3.0)
            let progress = fromProgress + (1.0 - fromProgress) * eased
            tooltipOpacity = progress
            tooltipOffsetY = spec.tooltipTravelY * (1.0 - progress)
            if u >= 1.0 {
                tooltipPhase = .visible
            }

        case .visible:
            tooltipOpacity = 1.0
            tooltipOffsetY = 0.0

        case let .lingering(releaseTime):
            let elapsed = now - releaseTime
            if elapsed >= spec.tooltipLingerDuration {
                if reduceMotion {
                    tooltipPhase = .hidden
                    tooltipOpacity = 0.0
                    tooltipOffsetY = spec.tooltipTravelY
                } else {
                    tooltipPhase = .exiting(startTime: releaseTime + spec.tooltipLingerDuration)
                }
            } else {
                tooltipOpacity = 1.0
                tooltipOffsetY = 0.0
            }

        case let .exiting(startTime):
            if reduceMotion {
                tooltipPhase = .hidden
                tooltipOpacity = 0.0
                tooltipOffsetY = spec.tooltipTravelY
                return
            }
            let raw = (now - startTime) / spec.tooltipExitDuration
            let u = min(1.0, max(0.0, raw))
            let progress = 1.0 - (u * u * (3.0 - 2.0 * u))
            tooltipOpacity = progress
            tooltipOffsetY = spec.tooltipTravelY * (1.0 - progress)
            if u >= 1.0 {
                tooltipPhase = .hidden
                tooltipOpacity = 0.0
                tooltipOffsetY = spec.tooltipTravelY
            }
        }
    }

    private static func steadySlotEnergies(norm: Double, thumbCenterX: Double, spec: SliderSpec) -> [Double] {
        (0..<spec.slotCount).map { i in
            let sx = spec.slotX(at: i)
            if sx <= thumbCenterX {
                return 0.45 + 0.55 * norm
            }
            return 0.0
        }
    }

    private static func computeSlotMotion(
        slotCount: Int,
        spec: SliderSpec,
        thumbCenterX: Double,
        motionEnergy: Double,
        elapsed: Double,
        kind: LiquidGlassSliderKind
    ) -> [Double] {
        guard motionEnergy > 0.002 else {
            return Array(repeating: 0.0, count: slotCount)
        }
        return (0..<slotCount).map { i in
            let sx = spec.slotX(at: i)
            let proximity = exp(-pow((sx - thumbCenterX) / 56.0, 2.0))
            let phaseShift: Double
            switch kind {
            case .fontSize:
                phaseShift = Double(i) * 0.48 - elapsed * 6.5
            case .primaryTextWidth:
                phaseShift = Double(i) * 0.52 - elapsed * 6.8
            case .panelWidth:
                phaseShift = Double(i) * 0.55 - elapsed * 7.2
            case .panelHeight:
                phaseShift = Double(i) * 0.50 - elapsed * 6.0
            case .glowIntensity:
                phaseShift = Double(i) * 0.62 - elapsed * 8.0
            }
            let pulse = 0.5 + 0.5 * sin(phaseShift)
            return motionEnergy * (0.45 * proximity + 0.55 * pulse * (0.35 + 0.65 * proximity))
        }
    }
}

// MARK: - Cached Metal Shader Resolver

private enum LiquidGlassShaderProvider {
    static let thumbShader: ShaderFunction? = {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib")
            ?? Bundle.main.url(forResource: "LiquidGlassThumb", withExtension: "metallib")
        else {
            return nil
        }
        return ShaderLibrary(url: url).liquidGlassThumb
    }()
}

// MARK: - Bespoke Parameter Backdrop Renderer (Zero Audio Equalizers)

private enum ParameterBackdropRenderer {
    static func draw(
        in ctx: inout GraphicsContext,
        snapshot: ParameterSliderSnapshot,
        spec: SliderSpec,
        kind: LiquidGlassSliderKind
    ) {
        let trackRect = CGRect(
            x: spec.effectPadX,
            y: spec.effectPadY,
            width: spec.totalWidth,
            height: spec.trackHeight
        )
        let pillPath = Path(roundedRect: trackRect, cornerRadius: spec.trackRadius, style: .continuous)
        let norm = snapshot.norm

        // Layer 1: Under-slider ambient occlusion shadow
        ctx.drawLayer { shadowCtx in
            shadowCtx.addFilter(.shadow(color: srgbHex(0x010101, opacity: 0.78), radius: 9.0, x: 0.0, y: 4.5))
            shadowCtx.fill(pillPath, with: .color(srgbHex(0x08090B)))
        }

        // Layer 2: Obsidian housing gradient
        let bodyGradient = Gradient(stops: [
            .init(color: srgbHex(0x141718), location: 0.0),
            .init(color: srgbHex(0x1C1E20), location: 0.50),
            .init(color: srgbHex(0x0D0D10), location: 1.0)
        ])
        ctx.fill(
            pillPath,
            with: .linearGradient(
                bodyGradient,
                startPoint: CGPoint(x: trackRect.midX, y: trackRect.minY),
                endPoint: CGPoint(x: trackRect.midX, y: trackRect.maxY)
            )
        )

        // Clipped interior: Vignette + kind-specific backlight + bespoke ticks/guides
        ctx.drawLayer { innerCtx in
            innerCtx.clip(to: pillPath)

            let capVignette = Gradient(stops: [
                .init(color: srgbHex(0x090A0C, opacity: 0.44), location: 0.0),
                .init(color: srgbHex(0x090A0C, opacity: 0.0), location: 0.14),
                .init(color: srgbHex(0x090A0C, opacity: 0.0), location: 0.86),
                .init(color: srgbHex(0x090A0C, opacity: 0.44), location: 1.0)
            ])
            innerCtx.fill(
                Path(trackRect),
                with: .linearGradient(
                    capVignette,
                    startPoint: CGPoint(x: trackRect.minX, y: trackRect.midY),
                    endPoint: CGPoint(x: trackRect.maxX, y: trackRect.midY)
                )
            )

            drawInternalBacklight(in: &innerCtx, trackRect: trackRect, snapshot: snapshot, spec: spec, kind: kind)
            drawTrackSlots(in: &innerCtx, trackRect: trackRect, snapshot: snapshot, spec: spec, kind: kind)

            // Inner 1px top bevel falloff
            let innerBevelRect = trackRect.insetBy(dx: 1.5, dy: 1.5)
            let innerBevelPath = Path(
                roundedRect: innerBevelRect,
                cornerRadius: max(4.0, spec.trackRadius - 1.5),
                style: .continuous
            )
            let innerRimGrad = Gradient(stops: [
                .init(color: srgbHex(0x2F2F31, opacity: 0.65), location: 0.0),
                .init(color: srgbHex(0x1A1C1E, opacity: 0.14), location: 0.25),
                .init(color: .clear, location: 0.65),
                .init(color: srgbHex(0x121213, opacity: 0.30), location: 1.0)
            ])
            innerCtx.stroke(
                innerBevelPath,
                with: .linearGradient(
                    innerRimGrad,
                    startPoint: CGPoint(x: innerBevelRect.midX, y: innerBevelRect.minY),
                    endPoint: CGPoint(x: innerBevelRect.midX, y: innerBevelRect.maxY)
                ),
                lineWidth: 1.0
            )
        }

        // Crisp 1px top grazing hairline
        let rimStrokeRect = trackRect.insetBy(dx: 0.5, dy: 0.5)
        let rimStrokePath = Path(
            roundedRect: rimStrokeRect,
            cornerRadius: max(4.0, spec.trackRadius - 0.5),
            style: .continuous
        )
        let hairlineGrad = Gradient(stops: [
            .init(color: srgbHex(0x3D3D3F), location: 0.0),
            .init(color: srgbHex(0x252729), location: 0.28),
            .init(color: srgbHex(0x141517), location: 0.75),
            .init(color: srgbHex(0x121213), location: 1.0)
        ])
        ctx.stroke(
            rimStrokePath,
            with: .linearGradient(
                hairlineGrad,
                startPoint: CGPoint(x: rimStrokeRect.midX, y: rimStrokeRect.minY),
                endPoint: CGPoint(x: rimStrokeRect.midX, y: rimStrokeRect.maxY)
            ),
            lineWidth: 1.0
        )

        _ = norm
    }

    private static func drawInternalBacklight(
        in innerCtx: inout GraphicsContext,
        trackRect: CGRect,
        snapshot: ParameterSliderSnapshot,
        spec: SliderSpec,
        kind: LiquidGlassSliderKind
    ) {
        let v = snapshot.norm
        if kind == .glowIntensity, v <= 0.005 {
            // Pitch dark dormant state when glow is off (0%)
            return
        }

        let thumbGlobalX = trackRect.minX + snapshot.thumbCenterX
        let activeSpan = max(16.0, (thumbGlobalX + snapshot.thumbW * 0.30) - trackRect.minX)
        let glowRect = CGRect(
            x: trackRect.minX,
            y: trackRect.minY,
            width: min(trackRect.width, activeSpan + 28.0),
            height: trackRect.height
        )

        let centerColor: Color
        let edgeColor: Color
        let boostAlpha = 0.20 + 0.58 * v + 0.14 * snapshot.motionEnergy

        switch kind {
        case .fontSize:
            let r = (30.0 + 34.0 * v) / 255.0
            let g = (34.0 + 40.0 * v) / 255.0
            let b = (40.0 + 50.0 * v) / 255.0
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha)
            edgeColor = Color(.sRGB, red: r * 0.65, green: g * 0.65, blue: b * 0.68, opacity: boostAlpha * 0.55)
        case .primaryTextWidth:
            let r = (24.0 + 30.0 * v) / 255.0
            let g = (38.0 + 54.0 * v) / 255.0
            let b = (46.0 + 66.0 * v) / 255.0
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha)
            edgeColor = Color(.sRGB, red: r * 0.60, green: g * 0.68, blue: b * 0.72, opacity: boostAlpha * 0.55)
        case .panelWidth, .panelHeight:
            let r = (24.0 + 34.0 * v) / 255.0
            let g = (33.0 + 48.0 * v) / 255.0
            let b = (42.0 + 64.0 * v) / 255.0
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha)
            edgeColor = Color(.sRGB, red: r * 0.62, green: g * 0.66, blue: b * 0.72, opacity: boostAlpha * 0.55)
        case .glowIntensity:
            let r = (44.0 + 54.0 * v) / 255.0
            let g = (34.0 + 44.0 * v) / 255.0
            let b = (62.0 + 74.0 * v) / 255.0
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha * 0.85)
            edgeColor = Color(.sRGB, red: r * 0.60, green: g * 0.62, blue: b * 0.68, opacity: boostAlpha * 0.48)
        }

        let verticalGlow = Gradient(stops: [
            .init(color: edgeColor, location: 0.0),
            .init(color: centerColor, location: 0.50),
            .init(color: edgeColor, location: 1.0)
        ])

        innerCtx.drawLayer { glowLayer in
            glowLayer.fill(
                Path(glowRect),
                with: .linearGradient(
                    verticalGlow,
                    startPoint: CGPoint(x: glowRect.midX, y: glowRect.minY),
                    endPoint: CGPoint(x: glowRect.midX, y: glowRect.maxY)
                )
            )
            let rightFadeStart = max(0.0, min(0.95, (activeSpan - 14.0) / trackRect.width))
            let rightFadeEnd = max(rightFadeStart + 0.04, min(1.0, (activeSpan + 24.0) / trackRect.width))
            let maskGrad = Gradient(stops: [
                .init(color: .white, location: 0.0),
                .init(color: .white, location: rightFadeStart),
                .init(color: .clear, location: rightFadeEnd),
                .init(color: .clear, location: 1.0)
            ])
            glowLayer.blendMode = .destinationIn
            glowLayer.fill(
                Path(trackRect),
                with: .linearGradient(
                    maskGrad,
                    startPoint: CGPoint(x: trackRect.minX, y: trackRect.midY),
                    endPoint: CGPoint(x: trackRect.maxX, y: trackRect.midY)
                )
            )
        }
    }

    private static func drawTrackSlots(
        in innerCtx: inout GraphicsContext,
        trackRect: CGRect,
        snapshot: ParameterSliderSnapshot,
        spec: SliderSpec,
        kind: LiquidGlassSliderKind
    ) {
        let centerY = trackRect.midY
        let v = snapshot.norm
        let glowDisabled = (kind == .glowIntensity && v <= 0.005)

        // Subtle horizontal caliper axis line behind panelWidth ticks
        if kind == .panelWidth {
            let axisEnd = min(trackRect.width - 12.0, snapshot.thumbCenterX + 6.0)
            let lineRect = CGRect(
                x: trackRect.minX + spec.slotStartX,
                y: centerY - 0.5,
                width: max(0.0, axisEnd - spec.slotStartX),
                height: 1.0
            )
            if lineRect.width > 2.0 {
                innerCtx.fill(
                    Path(lineRect),
                    with: .color(Color(.sRGB, red: 0.62, green: 0.78, blue: 0.96, opacity: 0.22 + 0.25 * snapshot.motionEnergy))
                )
            }
        }

        for i in 0..<spec.slotCount {
            let localX = spec.slotX(at: i)
            let bx = trackRect.minX + localX
            let energy = i < snapshot.slotEnergies.count ? snapshot.slotEnergies[i] : 0.0
            let motion = i < snapshot.slotMotion.count ? snapshot.slotMotion[i] : 0.0

            if glowDisabled || energy <= 0.02 {
                drawDormantDot(in: &innerCtx, bx: bx, centerY: centerY, dimmed: glowDisabled)
                continue
            }

            let slotRatio = Double(i) / Double(max(1, spec.slotCount - 1))

            switch kind {
            case .fontSize:
                // Graduated ascending typographic scale ticks (small left -> large right)
                let tickH = (6.0 + 13.0 * slotRatio) * (0.85 + 0.15 * energy) + 1.8 * motion
                let tickW: CGFloat = (i % 5 == 0) ? 2.6 : 2.0
                let tickRect = CGRect(x: bx - tickW * 0.5, y: centerY - tickH * 0.5, width: tickW, height: tickH)
                let path = Path(roundedRect: tickRect, cornerRadius: tickW * 0.5, style: .continuous)

                if motion > 0.05 || energy > 0.45 {
                    let haloRect = tickRect.insetBy(dx: -2.0, dy: -2.5)
                    let haloPath = Path(roundedRect: haloRect, cornerRadius: haloRect.width * 0.5, style: .continuous)
                    innerCtx.drawLayer { bloomCtx in
                        bloomCtx.addFilter(.blur(radius: 3.2))
                        bloomCtx.fill(
                            haloPath,
                            with: .color(Color(.sRGB, red: 0.76, green: 0.82, blue: 0.92, opacity: energy * (0.18 + 0.28 * motion)))
                        )
                    }
                }

                let tone = 0.66 + 0.30 * slotRatio * energy + 0.08 * motion
                innerCtx.fill(path, with: .color(Color(.sRGB, red: tone, green: tone + 0.02, blue: min(1.0, tone + 0.05), opacity: 0.85 + 0.15 * energy)))

            case .primaryTextWidth:
                // Centered reading-measure column bars (narrow focal column ticks + horizontal measure accent)
                let isBoundary = (i % 3 == 0)
                let barH = (isBoundary ? 14.5 : 8.0) * (0.84 + 0.16 * energy) + 1.8 * motion
                let barW: CGFloat = isBoundary ? 2.4 : 1.7
                let barRect = CGRect(x: bx - barW * 0.5, y: centerY - barH * 0.5, width: barW, height: barH)
                let path = Path(roundedRect: barRect, cornerRadius: barW * 0.5, style: .continuous)

                if isBoundary || motion > 0.06 {
                    let haloRect = barRect.insetBy(dx: -2.0, dy: -2.2)
                    let haloPath = Path(roundedRect: haloRect, cornerRadius: haloRect.width * 0.5, style: .continuous)
                    innerCtx.drawLayer { bloomCtx in
                        bloomCtx.addFilter(.blur(radius: 3.0))
                        bloomCtx.fill(
                            haloPath,
                            with: .color(Color(.sRGB, red: 0.44, green: 0.82, blue: 0.96, opacity: energy * (0.20 + 0.32 * motion)))
                        )
                    }
                }

                let barColor = isBoundary
                    ? Color(.sRGB, red: 0.84, green: 0.95, blue: 1.0, opacity: 0.94)
                    : Color(.sRGB, red: 0.54, green: 0.76, blue: 0.88, opacity: 0.72 + 0.22 * motion)
                innerCtx.fill(path, with: .color(barColor))

            case .panelWidth:
                // Architectural horizontal ruler / caliper major & minor ticks
                let isMajor = (i % 4 == 0)
                let tickH = (isMajor ? 16.5 : 9.5) * (0.82 + 0.18 * energy) + 2.0 * motion
                let tickW: CGFloat = isMajor ? 2.6 : 1.8
                let tickRect = CGRect(x: bx - tickW * 0.5, y: centerY - tickH * 0.5, width: tickW, height: tickH)
                let path = Path(roundedRect: tickRect, cornerRadius: tickW * 0.5, style: .continuous)

                if isMajor || motion > 0.06 {
                    let haloRect = tickRect.insetBy(dx: -2.0, dy: -2.5)
                    let haloPath = Path(roundedRect: haloRect, cornerRadius: haloRect.width * 0.5, style: .continuous)
                    innerCtx.drawLayer { bloomCtx in
                        bloomCtx.addFilter(.blur(radius: 3.4))
                        bloomCtx.fill(
                            haloPath,
                            with: .color(Color(.sRGB, red: 0.46, green: 0.72, blue: 0.98, opacity: energy * (0.20 + 0.34 * motion)))
                        )
                    }
                }

                let color = isMajor
                    ? Color(.sRGB, red: 0.86, green: 0.93, blue: 1.0, opacity: 0.95)
                    : Color(.sRGB, red: 0.60, green: 0.72, blue: 0.86, opacity: 0.72 + 0.22 * motion)
                innerCtx.fill(path, with: .color(color))

            case .panelHeight:
                // Paired vertical frame/line-height gauge brackets whose gap expands with height value
                let expansion = 4.5 + 11.5 * v + 1.8 * motion
                let bracketW: CGFloat = 5.4
                let bracketH: CGFloat = 2.1
                let topRect = CGRect(x: bx - bracketW * 0.5, y: centerY - expansion * 0.5 - bracketH * 0.5, width: bracketW, height: bracketH)
                let botRect = CGRect(x: bx - bracketW * 0.5, y: centerY + expansion * 0.5 - bracketH * 0.5, width: bracketW, height: bracketH)
                let stemRect = CGRect(x: bx - 0.6, y: centerY - expansion * 0.5, width: 1.2, height: expansion)

                if motion > 0.05 || energy > 0.5 {
                    let haloRect = CGRect(x: bx - 4.0, y: topRect.minY - 2.0, width: 8.0, height: expansion + 4.0 + bracketH)
                    innerCtx.drawLayer { bloomCtx in
                        bloomCtx.addFilter(.blur(radius: 3.2))
                        bloomCtx.fill(
                            Path(roundedRect: haloRect, cornerRadius: 3.0, style: .continuous),
                            with: .color(Color(.sRGB, red: 0.54, green: 0.74, blue: 0.98, opacity: energy * (0.16 + 0.30 * motion)))
                        )
                    }
                }

                innerCtx.fill(Path(stemRect), with: .color(Color(.sRGB, red: 0.54, green: 0.66, blue: 0.80, opacity: 0.42 * energy)))
                let capColor = Color(.sRGB, red: 0.82 + 0.14 * motion, green: 0.89 + 0.08 * motion, blue: 0.98, opacity: 0.78 + 0.22 * energy)
                innerCtx.fill(Path(roundedRect: topRect, cornerRadius: 1.0, style: .continuous), with: .color(capColor))
                innerCtx.fill(Path(roundedRect: botRect, cornerRadius: 1.0, style: .continuous), with: .color(capColor))

            case .glowIntensity:
                // Restrained prismatic lilac -> cyan -> amber spectral ticks scaled by glow intensity
                let tickH = (5.0 + 10.5 * v) * (0.78 + 0.22 * energy) + 2.2 * motion
                let tickW: CGFloat = 2.6
                let tickRect = CGRect(x: bx - tickW * 0.5, y: centerY - tickH * 0.5, width: tickW, height: tickH)
                let path = Path(roundedRect: tickRect, cornerRadius: tickW * 0.5, style: .continuous)

                let prismCol = prismSpectrumColor(at: slotRatio)
                let intensityFactor = min(1.0, (0.28 + 0.72 * v) * energy)

                if v > 0.08 {
                    let haloRect = tickRect.insetBy(dx: -2.2, dy: -2.6)
                    let haloPath = Path(roundedRect: haloRect, cornerRadius: haloRect.width * 0.5, style: .continuous)
                    innerCtx.drawLayer { bloomCtx in
                        bloomCtx.addFilter(.blur(radius: 3.6 + 2.0 * v))
                        bloomCtx.fill(
                            haloPath,
                            with: .color(Color(.sRGB, red: prismCol.r, green: prismCol.g, blue: prismCol.b, opacity: intensityFactor * (0.28 + 0.34 * motion)))
                        )
                    }
                }

                let lift = 0.18 * v + 0.22 * motion
                innerCtx.fill(
                    path,
                    with: .color(
                        Color(
                            .sRGB,
                            red: min(1.0, prismCol.r + lift),
                            green: min(1.0, prismCol.g + lift),
                            blue: min(1.0, prismCol.b + lift),
                            opacity: min(1.0, 0.35 + 0.65 * intensityFactor)
                        )
                    )
                )
            }
        }
    }

    private static func drawDormantDot(
        in innerCtx: inout GraphicsContext,
        bx: Double,
        centerY: CGFloat,
        dimmed: Bool
    ) {
        let dotW: CGFloat = 2.8
        let dotH: CGFloat = 4.6
        let dotRect = CGRect(x: bx - dotW * 0.5, y: centerY - dotH * 0.5, width: dotW, height: dotH)
        let dotPath = Path(roundedRect: dotRect, cornerRadius: dotW * 0.5, style: .continuous)
        let topHex: UInt32 = dimmed ? 0x45484B : 0x6B6D6E
        let midHex: UInt32 = dimmed ? 0x2B2D30 : 0x414447
        let botHex: UInt32 = 0x181A1C
        let dotGrad = Gradient(stops: [
            .init(color: srgbHex(topHex), location: 0.0),
            .init(color: srgbHex(midHex), location: 0.45),
            .init(color: srgbHex(botHex), location: 1.0)
        ])
        innerCtx.fill(
            dotPath,
            with: .linearGradient(
                dotGrad,
                startPoint: CGPoint(x: dotRect.midX, y: dotRect.minY),
                endPoint: CGPoint(x: dotRect.midX, y: dotRect.maxY)
            )
        )
    }

    private static func prismSpectrumColor(at t: Double) -> (r: Double, g: Double, b: Double) {
        // Soft jewel prism sweep: Lilac (#C084FC) -> Cyan (#38BDF8) -> Warm Amber (#FBBF24) -> Rose (#F472B6)
        let u = min(1.0, max(0.0, t))
        if u < 0.34 {
            let f = u / 0.34
            return (0.753 + (0.220 - 0.753) * f, 0.518 + (0.741 - 0.518) * f, 0.988 + (0.973 - 0.988) * f)
        } else if u < 0.68 {
            let f = (u - 0.34) / 0.34
            return (0.220 + (0.984 - 0.220) * f, 0.741 + (0.749 - 0.741) * f, 0.973 + (0.141 - 0.973) * f)
        } else {
            let f = (u - 0.68) / 0.32
            return (0.984 + (0.957 - 0.984) * f, 0.749 + (0.447 - 0.749) * f, 0.141 + (0.714 - 0.141) * f)
        }
    }

    static func srgbHex(_ hex: UInt32, opacity: Double = 1.0) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

// MARK: - 1:1 Undeformed Thumb Vector Icons

private struct PrimaryColumnWidthPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        let leftMargin = rect.minX + 1.0
        let rightMargin = rect.maxX - 1.0
        let top = rect.minY + 1.0
        let bot = rect.maxY - 1.0

        // Left and right reading-column boundary margins (| ... |)
        p.move(to: CGPoint(x: leftMargin, y: top))
        p.addLine(to: CGPoint(x: leftMargin, y: bot))
        p.move(to: CGPoint(x: rightMargin, y: top))
        p.addLine(to: CGPoint(x: rightMargin, y: bot))

        // Inner focused double-arrow (<->) between column boundaries
        let arrowLeft = leftMargin + 3.0
        let arrowRight = rightMargin - 3.0
        let headW: CGFloat = 2.4
        let headH: CGFloat = 2.4

        p.move(to: CGPoint(x: arrowLeft + 0.4, y: midY))
        p.addLine(to: CGPoint(x: arrowRight - 0.4, y: midY))

        p.move(to: CGPoint(x: arrowLeft + headW, y: midY - headH))
        p.addLine(to: CGPoint(x: arrowLeft, y: midY))
        p.addLine(to: CGPoint(x: arrowLeft + headW, y: midY + headH))

        p.move(to: CGPoint(x: arrowRight - headW, y: midY - headH))
        p.addLine(to: CGPoint(x: arrowRight, y: midY))
        p.addLine(to: CGPoint(x: arrowRight - headW, y: midY + headH))
        return p
    }
}

private struct HorizontalExpandArrowPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        let left = rect.minX + 1.5
        let right = rect.maxX - 1.5
        let headW = min(3.4, rect.width * 0.26)
        let headH = min(3.2, rect.height * 0.36)

        p.move(to: CGPoint(x: left + 0.5, y: midY))
        p.addLine(to: CGPoint(x: right - 0.5, y: midY))

        p.move(to: CGPoint(x: left + headW, y: midY - headH))
        p.addLine(to: CGPoint(x: left, y: midY))
        p.addLine(to: CGPoint(x: left + headW, y: midY + headH))

        p.move(to: CGPoint(x: right - headW, y: midY - headH))
        p.addLine(to: CGPoint(x: right, y: midY))
        p.addLine(to: CGPoint(x: right - headW, y: midY + headH))
        return p
    }
}

private struct VerticalExpandArrowPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midX = rect.midX
        let top = rect.minY + 1.5
        let bot = rect.maxY - 1.5
        let headW = min(3.2, rect.width * 0.36)
        let headH = min(3.4, rect.height * 0.26)

        p.move(to: CGPoint(x: midX, y: top + 0.5))
        p.addLine(to: CGPoint(x: midX, y: bot - 0.5))

        p.move(to: CGPoint(x: midX - headW, y: top + headH))
        p.addLine(to: CGPoint(x: midX, y: top))
        p.addLine(to: CGPoint(x: midX + headW, y: top + headH))

        p.move(to: CGPoint(x: midX - headW, y: bot - headH))
        p.addLine(to: CGPoint(x: midX, y: bot))
        p.addLine(to: CGPoint(x: midX + headW, y: bot - headH))
        return p
    }
}

private struct SparkleStarShape: Shape {
    let center: CGPoint
    let radius: CGFloat
    let innerRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.minX + center.x, y: rect.minY + center.y)
        let r = radius
        let ir = radius * innerRatio

        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + ir, y: c.y - ir))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + ir, y: c.y + ir))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - ir, y: c.y + ir))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - ir, y: c.y - ir))
        p.closeSubpath()
        return p
    }
}

private struct ThumbParameterIcon: View {
    let kind: LiquidGlassSliderKind
    let norm: Double

    private var sparkleTier: SparkleGlyphTier {
        if norm <= 0.005 { return .off }
        if norm < 0.40 { return .subtle }
        return .radiant
    }

    var body: some View {
        switch kind {
        case .fontSize:
            Text("Aa")
                .font(.system(size: 11.0, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.96))
                .frame(width: 20, height: 16)

        case .primaryTextWidth:
            PrimaryColumnWidthPath()
                .stroke(
                    Color.white.opacity(0.96),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 16, height: 10.5)

        case .panelWidth:
            HorizontalExpandArrowPath()
                .stroke(
                    Color.white.opacity(0.96),
                    style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 15, height: 10)

        case .panelHeight:
            VerticalExpandArrowPath()
                .stroke(
                    Color.white.opacity(0.96),
                    style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 10, height: 15)

        case .glowIntensity:
            ZStack {
                switch sparkleTier {
                case .off:
                    Circle()
                        .strokeBorder(Color.white.opacity(0.54), lineWidth: 1.35)
                        .frame(width: 10, height: 10)
                    Path { p in
                        p.move(to: CGPoint(x: 2.8, y: 12.2))
                        p.addLine(to: CGPoint(x: 12.2, y: 2.8))
                    }
                    .stroke(
                        Color.white.opacity(0.84),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )

                case .subtle:
                    SparkleStarShape(center: CGPoint(x: 7.5, y: 7.5), radius: 5.2, innerRatio: 0.25)
                        .fill(Color.white.opacity(0.94))

                case .radiant:
                    SparkleStarShape(center: CGPoint(x: 6.3, y: 8.2), radius: 5.0, innerRatio: 0.24)
                        .fill(Color.white)
                    SparkleStarShape(center: CGPoint(x: 12.0, y: 3.8), radius: 2.4, innerRatio: 0.28)
                        .fill(Color(red: 0.90, green: 0.87, blue: 1.0))
                    SparkleStarShape(center: CGPoint(x: 12.3, y: 11.4), radius: 1.6, innerRatio: 0.30)
                        .fill(Color(red: 0.78, green: 0.93, blue: 1.0))
                }
            }
            .frame(width: 15, height: 15)
        }
    }
}

// MARK: - Pure-SwiftUI Fallback Thumb

private struct PureSwiftUILiquidGlassThumb: View {
    let thumbW: CGFloat
    let thumbH: CGFloat
    let speedNorm: Double

    var body: some View {
        let outerR = min(thumbW, thumbH) * 0.38
        let inset: CGFloat = 9.0
        let innerW = max(12.0, thumbW - inset)
        let innerH = max(12.0, thumbH - inset)
        let innerR = min(innerW, innerH) * 0.36

        ZStack {
            RoundedRectangle(cornerRadius: outerR, style: .continuous)
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: ParameterBackdropRenderer.srgbHex(0x8894A4, opacity: 0.55), location: 0.0),
                            .init(color: ParameterBackdropRenderer.srgbHex(0x232830, opacity: 0.85), location: 0.45),
                            .init(color: ParameterBackdropRenderer.srgbHex(0x6E7989, opacity: 0.55), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: outerR, style: .continuous)
                        .strokeBorder(
                            AngularGradient(
                                stops: [
                                    .init(color: ParameterBackdropRenderer.srgbHex(0x2A3038), location: 0.00),
                                    .init(color: .white, location: 0.125),
                                    .init(color: ParameterBackdropRenderer.srgbHex(0x2568AB, opacity: 0.55 + 0.35 * speedNorm), location: 0.25),
                                    .init(color: .white, location: 0.375),
                                    .init(color: ParameterBackdropRenderer.srgbHex(0xC17E77, opacity: 0.50 + 0.35 * speedNorm), location: 0.50),
                                    .init(color: .white, location: 0.625),
                                    .init(color: ParameterBackdropRenderer.srgbHex(0x2568AB, opacity: 0.55 + 0.35 * speedNorm), location: 0.75),
                                    .init(color: .white, location: 0.875),
                                    .init(color: ParameterBackdropRenderer.srgbHex(0x2A3038), location: 1.00)
                                ],
                                center: .center
                            ),
                            lineWidth: 2.0
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: outerR, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.40), lineWidth: 0.75)
                )
                .shadow(color: Color.black.opacity(0.55), radius: 5.0, x: 0.0, y: 2.5)

            RoundedRectangle(cornerRadius: innerR + 1.0, style: .continuous)
                .fill(ParameterBackdropRenderer.srgbHex(0x131518))
                .frame(width: innerW + 2.5, height: innerH + 2.5)

            RoundedRectangle(cornerRadius: innerR, style: .continuous)
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: ParameterBackdropRenderer.srgbHex(0x73787C), location: 0.0),
                            .init(color: ParameterBackdropRenderer.srgbHex(0x474B50), location: 0.45),
                            .init(color: ParameterBackdropRenderer.srgbHex(0x393C40), location: 0.82),
                            .init(color: ParameterBackdropRenderer.srgbHex(0x3F4449), location: 1.0)
                        ],
                        center: UnitPoint(x: 0.5, y: 0.12),
                        startRadius: 1.0,
                        endRadius: max(innerW, innerH) * 0.85
                    )
                )
                .frame(width: innerW, height: innerH)
        }
        .frame(width: thumbW, height: thumbH)
    }
}

// MARK: - Font Helper (Slashed-Zero Monospace)

private func makeSlashedZeroMonospaceFont(size: CGFloat) -> Font {
    #if canImport(CoreText)
    let baseFont = CTFontCreateUIFontForLanguage(.userFixedPitch, size, nil)
        ?? CTFontCreateWithName("SFMono-Medium" as CFString, size, nil)
    let baseDesc = CTFontCopyFontDescriptor(baseFont)
    let featureDict: [CFString: Any] = [
        kCTFontFeatureTypeIdentifierKey: kTypographicExtrasType,
        kCTFontFeatureSelectorIdentifierKey: kSlashedZeroOnSelector
    ]
    let traitsDict: [CFString: Any] = [
        kCTFontWeightTrait: 0.23
    ]
    let attrs: [CFString: Any] = [
        kCTFontFeatureSettingsAttribute: [featureDict],
        kCTFontTraitsAttribute: traitsDict
    ]
    let slashedDesc = CTFontDescriptorCreateCopyWithAttributes(baseDesc, attrs as CFDictionary)
    let ctFont = CTFontCreateWithFontDescriptor(slashedDesc, size, nil)
    return Font(ctFont)
    #else
    return .system(size: size, weight: .medium, design: .monospaced)
    #endif
}

// MARK: - Production Interactive Component

public struct LiquidGlassParameterSlider: View {
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let step: Double
    private let kind: LiquidGlassSliderKind
    private let accessibilityLabelText: String
    private let valueFormatter: (Double) -> String
    private let manualDragSpeedNorm: Double?
    private let manualShowTooltip: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var engine: ParameterSliderPhysicsEngine
    @State private var isAnimating: Bool = false
    @State private var rmTick: UInt64 = 0
    @State private var rmLingerTask: Task<Void, Never>?

    public init(
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double = 1.0,
        kind: LiquidGlassSliderKind,
        accessibilityLabel: String,
        valueFormatter: @escaping (Double) -> String,
        manualDragSpeedNorm: Double? = nil,
        manualShowTooltip: Bool = false
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.kind = kind
        self.accessibilityLabelText = accessibilityLabel
        self.valueFormatter = valueFormatter
        self.manualDragSpeedNorm = manualDragSpeedNorm
        self.manualShowTooltip = manualShowTooltip

        let span = max(1e-6, range.upperBound - range.lowerBound)
        let initNorm = min(1.0, max(0.0, (value.wrappedValue - range.lowerBound) / span))
        self._engine = State(
            initialValue: ParameterSliderPhysicsEngine(
                initialNorm: initNorm,
                spec: SliderSpec(totalWidth: 320.0)
            )
        )
    }

    private var span: Double {
        max(1e-6, range.upperBound - range.lowerBound)
    }

    private func normalizedValue(for v: Double) -> Double {
        min(1.0, max(0.0, (v - range.lowerBound) / span))
    }

    private func quantizedValue(forNorm norm: Double) -> Double {
        let clampedNorm = min(1.0, max(0.0, norm))
        let raw = range.lowerBound + clampedNorm * span
        guard step > 0.0 else {
            return min(range.upperBound, max(range.lowerBound, raw))
        }
        let stepped = range.lowerBound + ((raw - range.lowerBound) / step).rounded() * step
        return min(range.upperBound, max(range.lowerBound, stepped))
    }

    private var isManualPreview: Bool {
        manualDragSpeedNorm != nil
    }

    private var shouldRunTimeline: Bool {
        !reduceMotion && !isManualPreview && isAnimating
    }

    public var body: some View {
        let tooltipActive = manualShowTooltip || isAnimating

        GeometryReader { proxy in
            let spec = SliderSpec(totalWidth: proxy.size.width)

            TimelineView(.animation(paused: !shouldRunTimeline)) { timeline in
                let _ = rmTick
                let now = shouldRunTimeline ? timeline.date.timeIntervalSinceReferenceDate : Date().timeIntervalSinceReferenceDate
                let snapshot = makeSnapshot(spec: spec, at: now)

                sliderBody(snapshot: snapshot, spec: spec)
            }
            .contentShape(
                RoundedRectangle(cornerRadius: spec.trackRadius, style: .continuous)
            )
            .gesture(
                DragGesture(minimumDistance: 0.0)
                    .onChanged { gesture in
                        guard !isManualPreview else { return }
                        engine.updateGeometryIfNeeded(spec)
                        engine.reduceMotion = reduceMotion
                        let eventNow = Date().timeIntervalSinceReferenceDate
                        if !engine.isDragging {
                            rmLingerTask?.cancel()
                            rmLingerTask = nil
                            engine.beginDrag(trackLocalX: gesture.startLocation.x, at: eventNow)
                            if !reduceMotion {
                                isAnimating = true
                            }
                        }
                        let nextNorm = engine.updateDrag(trackLocalX: gesture.location.x, at: eventNow)
                        let snapped = quantizedValue(forNorm: nextNorm)
                        if abs(snapped - value) > 1e-6 {
                            value = snapped
                        }
                        if reduceMotion {
                            rmTick &+= 1
                        }
                    }
                    .onEnded { _ in
                        guard !isManualPreview else { return }
                        engine.updateGeometryIfNeeded(spec)
                        engine.reduceMotion = reduceMotion
                        let eventNow = Date().timeIntervalSinceReferenceDate
                        let currentNorm = spec.norm(forTrackX: engine.targetX)
                        let snapped = quantizedValue(forNorm: currentNorm)
                        if abs(snapped - value) > 1e-6 {
                            value = snapped
                        }
                        let snappedNorm = normalizedValue(for: snapped)
                        engine.endDrag(finalSnappedNorm: snappedNorm, at: eventNow)

                        if reduceMotion {
                            rmTick &+= 1
                            rmLingerTask?.cancel()
                            rmLingerTask = Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(700))
                                guard !Task.isCancelled else { return }
                                engine.step(at: Date().timeIntervalSinceReferenceDate)
                                rmTick &+= 1
                            }
                        } else {
                            isAnimating = true
                        }
                    }
            )
        }
        .frame(minWidth: 180.0, maxWidth: .infinity)
        .frame(height: 42.0)
        .zIndex(tooltipActive ? 10.0 : 0.0)
        .onChange(of: value) { _, newValue in
            engine.reduceMotion = reduceMotion
            engine.syncExternalNorm(normalizedValue(for: newValue))
            if reduceMotion {
                rmTick &+= 1
            } else if !isManualPreview, !engine.isEffectivelySettled {
                engine.settledScheduled = false
                isAnimating = true
            }
        }
        .onChange(of: reduceMotion) { _, isReduced in
            engine.reduceMotion = isReduced
            if isReduced {
                isAnimating = false
                rmTick &+= 1
            } else {
                rmLingerTask?.cancel()
                rmLingerTask = nil
            }
        }
        .onDisappear {
            rmLingerTask?.cancel()
            rmLingerTask = nil
            isAnimating = false
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(valueFormatter(value))
        .accessibilityAdjustableAction { direction in
            let delta = (step > 0.0) ? step : (span / 20.0)
            let nextRaw = value + (direction == .increment ? delta : -delta)
            let next = quantizedValue(forNorm: normalizedValue(for: nextRaw))
            value = next
            engine.reduceMotion = reduceMotion
            engine.snapForAccessibility(norm: normalizedValue(for: next))
            if reduceMotion {
                rmTick &+= 1
            } else if !isManualPreview {
                engine.settledScheduled = false
                isAnimating = true
            }
        }
    }

    @ViewBuilder
    private func sliderBody(snapshot: ParameterSliderSnapshot, spec: SliderSpec) -> some View {
        let layoutMidY = spec.layoutHeight * 0.5
        let thumbInCanvas = CGPoint(
            x: spec.effectPadX + snapshot.thumbCenterX,
            y: spec.effectPadY + spec.trackHeight * 0.5
        )
        let tooltipCenterY = layoutMidY - spec.trackHeight * 0.5 - 7.0 - 14.0
        let clampedTooltipX = min(
            max(44.0, CGFloat(snapshot.thumbCenterX)),
            max(44.0, spec.totalWidth - 44.0)
        )

        ZStack(alignment: .topLeading) {
            ZStack {
                if let thumbShader = LiquidGlassShaderProvider.thumbShader {
                    Canvas { ctx, _ in
                        ParameterBackdropRenderer.draw(
                            in: &ctx,
                            snapshot: snapshot,
                            spec: spec,
                            kind: kind
                        )
                    }
                    .frame(width: spec.canvasWidth, height: spec.canvasHeight)
                    .layerEffect(
                        thumbShader(
                            .float2(Float(thumbInCanvas.x), Float(thumbInCanvas.y)),
                            .float2(Float(snapshot.thumbW * 0.5), Float(snapshot.thumbH * 0.5)),
                            .float(Float(snapshot.speedNorm)),
                            .float(Float(snapshot.scaleFactor))
                        ),
                        maxSampleOffset: spec.maxSampleOffset
                    )
                } else {
                    ZStack(alignment: .topLeading) {
                        Canvas { ctx, _ in
                            ParameterBackdropRenderer.draw(
                                in: &ctx,
                                snapshot: snapshot,
                                spec: spec,
                                kind: kind
                            )
                        }
                        .frame(width: spec.canvasWidth, height: spec.canvasHeight)

                        PureSwiftUILiquidGlassThumb(
                            thumbW: CGFloat(snapshot.thumbW),
                            thumbH: CGFloat(snapshot.thumbH),
                            speedNorm: snapshot.speedNorm
                        )
                        .position(x: thumbInCanvas.x, y: thumbInCanvas.y)
                    }
                }
            }
            .frame(width: spec.canvasWidth, height: spec.canvasHeight)
            .position(x: spec.totalWidth * 0.5, y: layoutMidY)

            // Crisp 1:1 undeformed thumb vector icon (zero stretching during velocity warp)
            ThumbParameterIcon(kind: kind, norm: snapshot.norm)
                .position(x: CGFloat(snapshot.thumbCenterX), y: layoutMidY)
                .allowsHitTesting(false)

            // Floating slashed-zero tabular monospace value pill above thumb
            if snapshot.tooltipOpacity > 0.001 {
                Text(valueFormatter(value))
                    .font(makeSlashedZeroMonospaceFont(size: 13.5))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10.0)
                    .frame(minWidth: 62.0, minHeight: 28.0, maxHeight: 28.0)
                    .background(
                        RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                            .fill(ParameterBackdropRenderer.srgbHex(0x111314))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                            .strokeBorder(ParameterBackdropRenderer.srgbHex(0x25282B), lineWidth: 1.0)
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 7.0, x: 0.0, y: 3.5)
                    .position(x: clampedTooltipX, y: tooltipCenterY + snapshot.tooltipOffsetY)
                    .opacity(snapshot.tooltipOpacity)
                    .zIndex(10.0)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: spec.totalWidth, height: spec.layoutHeight)
    }

    private func makeSnapshot(spec: SliderSpec, at now: TimeInterval) -> ParameterSliderSnapshot {
        engine.updateGeometryIfNeeded(spec)
        engine.reduceMotion = reduceMotion

        if let manualSpeed = manualDragSpeedNorm {
            return engine.makeManualSnapshot(
                norm: normalizedValue(for: value),
                speedNorm: manualSpeed,
                showTooltip: manualShowTooltip,
                kind: kind
            )
        }

        engine.syncExternalNorm(normalizedValue(for: value))
        engine.step(at: now)

        if isAnimating && engine.isEffectivelySettled && !engine.settledScheduled {
            engine.settledScheduled = true
            Task { @MainActor in
                if engine.isEffectivelySettled {
                    isAnimating = false
                }
                engine.settledScheduled = false
            }
        }

        var snap = engine.makeSnapshot(at: now, kind: kind)
        if manualShowTooltip, snap.tooltipOpacity < 0.99 {
            snap = ParameterSliderSnapshot(
                norm: snap.norm,
                thumbCenterX: snap.thumbCenterX,
                thumbW: snap.thumbW,
                thumbH: snap.thumbH,
                speedNorm: snap.speedNorm,
                scaleFactor: snap.scaleFactor,
                motionEnergy: snap.motionEnergy,
                slotEnergies: snap.slotEnergies,
                slotMotion: snap.slotMotion,
                elapsed: snap.elapsed,
                tooltipOpacity: 1.0,
                tooltipOffsetY: 0.0
            )
        }
        return snap
    }
}
