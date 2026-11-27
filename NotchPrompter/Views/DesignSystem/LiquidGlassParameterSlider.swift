//
//  LiquidGlassParameterSlider.swift
//  NotchPrompter
//
//  Bespoke Metal refractive Liquid-Glass parameter sliders tailored to typography,
//  window dimensions, and prismatic glow controls with zero idle CPU overhead.
//

import SwiftUI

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
                        engine.endDrag(finalSnappedNorm: normalizedValue(for: snapped), at: eventNow)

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
        .frame(height: SliderSpec.defaultLayoutHeight)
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
        let tooltipCenterY = layoutMidY - spec.trackHeight * 0.5 - 6.0 - 13.0
        let clampedTooltipX = min(
            max(44.0, CGFloat(snapshot.thumbCenterX)),
            max(44.0, spec.totalWidth - 44.0)
        )

        ZStack(alignment: .topLeading) {
            ZStack {
                if let thumbShader = MetalShaderRegistry.liquidGlassThumb {
                    Canvas { ctx, _ in
                        ParameterBackdropRenderer.draw(in: &ctx, snapshot: snapshot, spec: spec, kind: kind)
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
                            ParameterBackdropRenderer.draw(in: &ctx, snapshot: snapshot, spec: spec, kind: kind)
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

            // Crisp 1:1 undeformed thumb vector icon
            ThumbParameterIcon(kind: kind, norm: snapshot.norm)
                .position(x: CGFloat(snapshot.thumbCenterX), y: layoutMidY)
                .allowsHitTesting(false)

            // Floating slashed-zero tabular monospace value pill above thumb
            if snapshot.tooltipOpacity > 0.001 {
                Text(valueFormatter(value))
                    .font(ObsidianGlassFont.slashedZeroMono(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 9.0)
                    .frame(minWidth: 58.0, minHeight: 26.0, maxHeight: 26.0)
                    .background(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .fill(ObsidianGlassPalette.tooltipFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .strokeBorder(ObsidianGlassPalette.tooltipBorder, lineWidth: 1.0)
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 6.0, x: 0.0, y: 3.0)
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
