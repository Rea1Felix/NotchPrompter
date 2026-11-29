//
//  LiquidGlassSliderPhysics.swift
//  NotchPrompter
//
//  Geometry specification, immutable render snapshot, tooltip state machine, and
//  frame-rate independent physics engine for LiquidGlassParameterSlider.
//

import SwiftUI

// MARK: - Public Parameter Kind

public enum LiquidGlassSliderKind: Equatable, Sendable {
    case fontSize
    case primaryTextWidth
    case panelWidth
    case panelHeight
    case backgroundOpacity
    case glowIntensity
}

// MARK: - Responsive Geometry & Physics Spec

struct SliderSpec: Sendable {
    static let defaultLayoutHeight: CGFloat = 30.0

    let totalWidth: CGFloat
    let trackHeight: CGFloat = 23.0
    let trackRadius: CGFloat = 11.5
    let effectPadX: CGFloat = 20.0
    let effectPadY: CGFloat = 10.0
    let layoutHeight: CGFloat = SliderSpec.defaultLayoutHeight
    let maxSampleOffset = CGSize(width: 24.0, height: 24.0)

    let thumbRestSize: Double = 22.0
    let thumbPressW: Double = 23.6
    let thumbPressH: Double = 20.8
    let velocityBaseW: Double = 23.5
    let velocityBaseH: Double = 20.8
    let maxThumbW: Double = 32.0
    let minThumbH: Double = 18.0
    let speedNormDenom: Double = 650.0

    let followRate: Double = 21.0
    let velocitySmoothRate: Double = 24.0
    let morphRate: Double = 22.0
    let energyAttackRate: Double = 16.5
    let energyDecayRate: Double = 7.5

    let tooltipEnterDuration: Double = 0.183
    let tooltipLingerDuration: Double = 0.700
    let tooltipExitDuration: Double = 0.200
    let tooltipTravelY: Double = 7.0

    let slotCount: Int
    let slotStartX: Double
    let slotPitch: Double
    let travelMin: Double
    let travelMax: Double
    let travelSpan: Double

    init(totalWidth: CGFloat) {
        let clampedW = max(180.0, totalWidth)
        self.totalWidth = clampedW
        let tMin = thumbRestSize * 0.5 + 1.0 // concentric 1pt inset inside 11.5pt pill end-cap
        let tMax = max(tMin + 24.0, Double(clampedW) - tMin)
        self.travelMin = tMin
        self.travelMax = tMax
        self.travelSpan = tMax - tMin

        let usable = max(80.0, Double(clampedW) - 20.0)
        let count = max(12, min(28, Int((usable / 13.0).rounded()) + 1))
        self.slotCount = count
        self.slotStartX = 10.0
        self.slotPitch = usable / Double(max(1, count - 1))
    }

    var scaleFactor: Double { thumbRestSize / 80.0 }
    var canvasWidth: CGFloat { totalWidth + effectPadX * 2.0 }
    var canvasHeight: CGFloat { trackHeight + effectPadY * 2.0 }
    var velocitySlopeW: Double { (maxThumbW - velocityBaseW) / speedNormDenom }
    var velocitySlopeH: Double { (velocityBaseH - minThumbH) / speedNormDenom }

    func slotX(at index: Int) -> Double {
        slotStartX + Double(index) * slotPitch
    }

    func trackX(forNorm norm: Double) -> Double {
        travelMin + min(1.0, max(0.0, norm)) * travelSpan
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

enum SparkleGlyphTier: Equatable, Sendable {
    case off
    case subtle
    case radiant
}

struct ParameterSliderSnapshot: Sendable {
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

enum TooltipPhase: Equatable {
    case hidden
    case entering(startTime: TimeInterval, fromProgress: Double)
    case visible
    case lingering(releaseTime: TimeInterval)
    case exiting(startTime: TimeInterval)
}

// MARK: - Frame-Rate Independent Physics Engine

@MainActor
final class ParameterSliderPhysicsEngine {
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
        if isDragging || tooltipPhase != .hidden { return false }
        let clampedTarget = min(spec.travelMax, max(spec.travelMin, targetX))
        if abs(thumbCenterX - clampedTarget) >= 0.05 { return false }
        if abs(vx) >= 0.5 || pressAmount >= 0.002 || dragMotionEnergy >= 0.002 { return false }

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
        tooltipPhase = .entering(startTime: now, fromProgress: tooltipOpacity)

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
        targetX = min(spec.travelMax, max(spec.travelMin, pointerX - grabOffset))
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
        dragMotionEnergy += (targetMotionEnergy - dragMotionEnergy) * (1.0 - exp(-energyRate * dt))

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
            let u = min(1.0, max(0.0, (now - startTime) / spec.tooltipEnterDuration))
            let eased = 1.0 - pow(1.0 - u, 3.0)
            let progress = fromProgress + (1.0 - fromProgress) * eased
            tooltipOpacity = progress
            tooltipOffsetY = spec.tooltipTravelY * (1.0 - progress)
            if u >= 1.0 { tooltipPhase = .visible }

        case .visible:
            tooltipOpacity = 1.0
            tooltipOffsetY = 0.0

        case let .lingering(releaseTime):
            if now - releaseTime >= spec.tooltipLingerDuration {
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
            let u = min(1.0, max(0.0, (now - startTime) / spec.tooltipExitDuration))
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
            spec.slotX(at: i) <= thumbCenterX ? (0.45 + 0.55 * norm) : 0.0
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
            case .fontSize: phaseShift = Double(i) * 0.48 - elapsed * 6.5
            case .primaryTextWidth: phaseShift = Double(i) * 0.52 - elapsed * 6.8
            case .panelWidth: phaseShift = Double(i) * 0.55 - elapsed * 7.2
            case .panelHeight: phaseShift = Double(i) * 0.50 - elapsed * 6.0
            case .backgroundOpacity: phaseShift = Double(i) * 0.44 - elapsed * 5.8
            case .glowIntensity: phaseShift = Double(i) * 0.62 - elapsed * 8.0
            }
            let pulse = 0.5 + 0.5 * sin(phaseShift)
            return motionEnergy * (0.45 * proximity + 0.55 * pulse * (0.35 + 0.65 * proximity))
        }
    }
}
