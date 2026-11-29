//
//  LiquidGlassSliderArtwork.swift
//  NotchPrompter
//
//  Obsidian track backdrop drawing, kind-specific slot guides, 1:1 non-deforming
//  vector thumb glyphs, and pure-SwiftUI fallback thumb rendering.
//

import SwiftUI

// MARK: - Bespoke Parameter Backdrop Renderer (Zero Audio Equalizers)

enum ParameterBackdropRenderer {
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

        // Layer 1: Under-slider ambient occlusion shadow
        ctx.drawLayer { shadowCtx in
            shadowCtx.addFilter(.shadow(color: ObsidianGlassPalette.srgbHex(0x010101, opacity: 0.78), radius: 9.0, x: 0.0, y: 4.5))
            shadowCtx.fill(pillPath, with: .color(ObsidianGlassPalette.srgbHex(0x08090B)))
        }

        // Layer 2: Obsidian housing gradient
        let bodyGradient = Gradient(stops: [
            .init(color: ObsidianGlassPalette.housingTop, location: 0.0),
            .init(color: ObsidianGlassPalette.housingMid, location: 0.50),
            .init(color: ObsidianGlassPalette.housingBottom, location: 1.0)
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
                .init(color: ObsidianGlassPalette.srgbHex(0x090A0C, opacity: 0.44), location: 0.0),
                .init(color: ObsidianGlassPalette.srgbHex(0x090A0C, opacity: 0.0), location: 0.14),
                .init(color: ObsidianGlassPalette.srgbHex(0x090A0C, opacity: 0.0), location: 0.86),
                .init(color: ObsidianGlassPalette.srgbHex(0x090A0C, opacity: 0.44), location: 1.0)
            ])
            innerCtx.fill(
                Path(trackRect),
                with: .linearGradient(
                    capVignette,
                    startPoint: CGPoint(x: trackRect.minX, y: trackRect.midY),
                    endPoint: CGPoint(x: trackRect.maxX, y: trackRect.midY)
                )
            )

            drawInternalBacklight(in: &innerCtx, trackRect: trackRect, snapshot: snapshot, kind: kind)
            drawTrackSlots(in: &innerCtx, trackRect: trackRect, snapshot: snapshot, spec: spec, kind: kind)

            let innerBevelRect = trackRect.insetBy(dx: 1.5, dy: 1.5)
            let innerBevelPath = Path(
                roundedRect: innerBevelRect,
                cornerRadius: max(4.0, spec.trackRadius - 1.5),
                style: .continuous
            )
            let innerRimGrad = Gradient(stops: [
                .init(color: ObsidianGlassPalette.srgbHex(0x2F2F31, opacity: 0.65), location: 0.0),
                .init(color: ObsidianGlassPalette.srgbHex(0x1A1C1E, opacity: 0.14), location: 0.25),
                .init(color: .clear, location: 0.65),
                .init(color: ObsidianGlassPalette.srgbHex(0x121213, opacity: 0.30), location: 1.0)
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
            .init(color: ObsidianGlassPalette.topSpecularHairline, location: 0.0),
            .init(color: ObsidianGlassPalette.srgbHex(0x252729), location: 0.28),
            .init(color: ObsidianGlassPalette.srgbHex(0x141517), location: 0.75),
            .init(color: ObsidianGlassPalette.srgbHex(0x121213), location: 1.0)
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
    }

    private static func drawInternalBacklight(
        in innerCtx: inout GraphicsContext,
        trackRect: CGRect,
        snapshot: ParameterSliderSnapshot,
        kind: LiquidGlassSliderKind
    ) {
        let v = snapshot.norm
        if kind == .glowIntensity, v <= 0.005 {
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
            let (r, g, b) = ((30.0 + 34.0 * v) / 255.0, (34.0 + 40.0 * v) / 255.0, (40.0 + 50.0 * v) / 255.0)
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha)
            edgeColor = Color(.sRGB, red: r * 0.65, green: g * 0.65, blue: b * 0.68, opacity: boostAlpha * 0.55)
        case .primaryTextWidth:
            let (r, g, b) = ((24.0 + 30.0 * v) / 255.0, (38.0 + 54.0 * v) / 255.0, (46.0 + 66.0 * v) / 255.0)
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha)
            edgeColor = Color(.sRGB, red: r * 0.60, green: g * 0.68, blue: b * 0.72, opacity: boostAlpha * 0.55)
        case .panelWidth, .panelHeight:
            let (r, g, b) = ((24.0 + 34.0 * v) / 255.0, (33.0 + 48.0 * v) / 255.0, (42.0 + 64.0 * v) / 255.0)
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha)
            edgeColor = Color(.sRGB, red: r * 0.62, green: g * 0.66, blue: b * 0.72, opacity: boostAlpha * 0.55)
        case .backgroundOpacity:
            let (r, g, b) = ((34.0 + 38.0 * v) / 255.0, (40.0 + 46.0 * v) / 255.0, (48.0 + 58.0 * v) / 255.0)
            centerColor = Color(.sRGB, red: r, green: g, blue: b, opacity: boostAlpha * 0.90)
            edgeColor = Color(.sRGB, red: r * 0.64, green: g * 0.68, blue: b * 0.74, opacity: boostAlpha * 0.50)
        case .glowIntensity:
            let (r, g, b) = ((44.0 + 54.0 * v) / 255.0, (34.0 + 44.0 * v) / 255.0, (62.0 + 74.0 * v) / 255.0)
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

        if kind == .panelWidth {
            let axisEnd = min(trackRect.width - 10.0, snapshot.thumbCenterX + 5.0)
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
            let bx = trackRect.minX + spec.slotX(at: i)
            let energy = i < snapshot.slotEnergies.count ? snapshot.slotEnergies[i] : 0.0
            let motion = i < snapshot.slotMotion.count ? snapshot.slotMotion[i] : 0.0

            if glowDisabled || energy <= 0.02 {
                drawDormantDot(in: &innerCtx, bx: bx, centerY: centerY, dimmed: glowDisabled)
                continue
            }

            let slotRatio = Double(i) / Double(max(1, spec.slotCount - 1))

            switch kind {
            case .fontSize:
                let tickH = (4.2 + 8.6 * slotRatio) * (0.85 + 0.15 * energy) + 1.2 * motion
                let tickW: CGFloat = (i % 5 == 0) ? 2.2 : 1.7
                let tickRect = CGRect(x: bx - tickW * 0.5, y: centerY - tickH * 0.5, width: tickW, height: tickH)
                if motion > 0.05 || energy > 0.45 {
                    drawSlotBloom(in: &innerCtx, rect: tickRect.insetBy(dx: -1.6, dy: -1.8), blurRadius: 2.5, color: Color(.sRGB, red: 0.76, green: 0.82, blue: 0.92, opacity: energy * (0.18 + 0.28 * motion)))
                }
                let tone = 0.66 + 0.30 * slotRatio * energy + 0.08 * motion
                innerCtx.fill(Path(roundedRect: tickRect, cornerRadius: tickW * 0.5, style: .continuous), with: .color(Color(.sRGB, red: tone, green: tone + 0.02, blue: min(1.0, tone + 0.05), opacity: 0.85 + 0.15 * energy)))

            case .primaryTextWidth:
                let isBoundary = (i % 3 == 0)
                let barH = (isBoundary ? 11.2 : 6.2) * (0.84 + 0.16 * energy) + 1.2 * motion
                let barW: CGFloat = isBoundary ? 2.1 : 1.5
                let barRect = CGRect(x: bx - barW * 0.5, y: centerY - barH * 0.5, width: barW, height: barH)
                if isBoundary || motion > 0.06 {
                    drawSlotBloom(in: &innerCtx, rect: barRect.insetBy(dx: -1.6, dy: -1.8), blurRadius: 2.5, color: Color(.sRGB, red: 0.44, green: 0.82, blue: 0.96, opacity: energy * (0.20 + 0.32 * motion)))
                }
                let barColor = isBoundary
                    ? Color(.sRGB, red: 0.84, green: 0.95, blue: 1.0, opacity: 0.94)
                    : Color(.sRGB, red: 0.54, green: 0.76, blue: 0.88, opacity: 0.72 + 0.22 * motion)
                innerCtx.fill(Path(roundedRect: barRect, cornerRadius: barW * 0.5, style: .continuous), with: .color(barColor))

            case .panelWidth:
                let isMajor = (i % 4 == 0)
                let tickH = (isMajor ? 12.2 : 7.0) * (0.82 + 0.18 * energy) + 1.3 * motion
                let tickW: CGFloat = isMajor ? 2.2 : 1.5
                let tickRect = CGRect(x: bx - tickW * 0.5, y: centerY - tickH * 0.5, width: tickW, height: tickH)
                if isMajor || motion > 0.06 {
                    drawSlotBloom(in: &innerCtx, rect: tickRect.insetBy(dx: -1.6, dy: -1.8), blurRadius: 2.5, color: Color(.sRGB, red: 0.46, green: 0.72, blue: 0.98, opacity: energy * (0.20 + 0.34 * motion)))
                }
                let color = isMajor
                    ? Color(.sRGB, red: 0.86, green: 0.93, blue: 1.0, opacity: 0.95)
                    : Color(.sRGB, red: 0.60, green: 0.72, blue: 0.86, opacity: 0.72 + 0.22 * motion)
                innerCtx.fill(Path(roundedRect: tickRect, cornerRadius: tickW * 0.5, style: .continuous), with: .color(color))

            case .panelHeight:
                let expansion = 3.2 + 8.2 * v + 1.2 * motion
                let bracketW: CGFloat = 4.6
                let bracketH: CGFloat = 1.7
                let topRect = CGRect(x: bx - bracketW * 0.5, y: centerY - expansion * 0.5 - bracketH * 0.5, width: bracketW, height: bracketH)
                let botRect = CGRect(x: bx - bracketW * 0.5, y: centerY + expansion * 0.5 - bracketH * 0.5, width: bracketW, height: bracketH)
                let stemRect = CGRect(x: bx - 0.55, y: centerY - expansion * 0.5, width: 1.1, height: expansion)
                if motion > 0.05 || energy > 0.5 {
                    drawSlotBloom(in: &innerCtx, rect: CGRect(x: bx - 3.2, y: topRect.minY - 1.5, width: 6.4, height: expansion + 3.0 + bracketH), blurRadius: 2.5, cornerRadius: 2.5, color: Color(.sRGB, red: 0.54, green: 0.74, blue: 0.98, opacity: energy * (0.16 + 0.30 * motion)))
                }
                innerCtx.fill(Path(stemRect), with: .color(Color(.sRGB, red: 0.54, green: 0.66, blue: 0.80, opacity: 0.42 * energy)))
                let capColor = Color(.sRGB, red: 0.82 + 0.14 * motion, green: 0.89 + 0.08 * motion, blue: 0.98, opacity: 0.78 + 0.22 * energy)
                innerCtx.fill(Path(roundedRect: topRect, cornerRadius: 0.85, style: .continuous), with: .color(capColor))
                innerCtx.fill(Path(roundedRect: botRect, cornerRadius: 0.85, style: .continuous), with: .color(capColor))

            case .backgroundOpacity:
                // Frosted-glass stepped density bars ramping smoothly from sheer to solid obsidian-ice.
                let isMajor = (i % 4 == 0)
                let barW: CGFloat = isMajor ? 2.2 : 1.75
                let barH = (isMajor ? 10.6 : 8.2) * (0.82 + 0.18 * energy) + 1.1 * motion
                let barRect = CGRect(x: bx - barW * 0.5, y: centerY - barH * 0.5, width: barW, height: barH)
                let frostedOpacity = (0.20 + 0.78 * slotRatio) * energy
                if motion > 0.05 || (slotRatio > 0.55 && energy > 0.55) {
                    drawSlotBloom(in: &innerCtx, rect: barRect.insetBy(dx: -1.5, dy: -1.7), blurRadius: 2.3, color: Color(.sRGB, red: 0.64, green: 0.80, blue: 0.96, opacity: frostedOpacity * (0.18 + 0.30 * motion)))
                }
                let barGrad = Gradient(stops: [
                    .init(color: Color(.sRGB, red: 0.90, green: 0.95, blue: 1.0, opacity: min(1.0, frostedOpacity + 0.10)), location: 0.0),
                    .init(color: Color(.sRGB, red: 0.62, green: 0.76, blue: 0.90, opacity: frostedOpacity * 0.76), location: 1.0)
                ])
                innerCtx.fill(
                    Path(roundedRect: barRect, cornerRadius: barW * 0.5, style: .continuous),
                    with: .linearGradient(barGrad, startPoint: CGPoint(x: barRect.midX, y: barRect.minY), endPoint: CGPoint(x: barRect.midX, y: barRect.maxY))
                )

            case .glowIntensity:
                let tickH = (3.8 + 7.8 * v) * (0.78 + 0.22 * energy) + 1.4 * motion
                let tickW: CGFloat = 2.2
                let tickRect = CGRect(x: bx - tickW * 0.5, y: centerY - tickH * 0.5, width: tickW, height: tickH)
                let prismCol = prismSpectrumColor(at: slotRatio)
                let intensityFactor = min(1.0, (0.28 + 0.72 * v) * energy)
                if v > 0.08 {
                    drawSlotBloom(in: &innerCtx, rect: tickRect.insetBy(dx: -1.7, dy: -1.8), blurRadius: 2.5 + 1.4 * v, color: Color(.sRGB, red: prismCol.r, green: prismCol.g, blue: prismCol.b, opacity: intensityFactor * (0.28 + 0.34 * motion)))
                }
                let lift = 0.18 * v + 0.22 * motion
                innerCtx.fill(
                    Path(roundedRect: tickRect, cornerRadius: tickW * 0.5, style: .continuous),
                    with: .color(Color(.sRGB, red: min(1.0, prismCol.r + lift), green: min(1.0, prismCol.g + lift), blue: min(1.0, prismCol.b + lift), opacity: min(1.0, 0.35 + 0.65 * intensityFactor)))
                )
            }
        }
    }

    private static func drawSlotBloom(
        in innerCtx: inout GraphicsContext,
        rect: CGRect,
        blurRadius: CGFloat,
        cornerRadius: CGFloat? = nil,
        color: Color
    ) {
        let radius = cornerRadius ?? (rect.width * 0.5)
        let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        innerCtx.drawLayer { bloomCtx in
            bloomCtx.addFilter(.blur(radius: blurRadius))
            bloomCtx.fill(path, with: .color(color))
        }
    }

    private static func drawDormantDot(in innerCtx: inout GraphicsContext, bx: Double, centerY: CGFloat, dimmed: Bool) {
        let dotW: CGFloat = 2.3
        let dotH: CGFloat = 3.6
        let dotRect = CGRect(x: bx - dotW * 0.5, y: centerY - dotH * 0.5, width: dotW, height: dotH)
        let dotPath = Path(roundedRect: dotRect, cornerRadius: dotW * 0.5, style: .continuous)
        let dotGrad = Gradient(stops: [
            .init(color: ObsidianGlassPalette.srgbHex(dimmed ? 0x45484B : 0x6B6D6E), location: 0.0),
            .init(color: ObsidianGlassPalette.srgbHex(dimmed ? 0x2B2D30 : 0x414447), location: 0.45),
            .init(color: ObsidianGlassPalette.srgbHex(0x181A1C), location: 1.0)
        ])
        innerCtx.fill(
            dotPath,
            with: .linearGradient(dotGrad, startPoint: CGPoint(x: dotRect.midX, y: dotRect.minY), endPoint: CGPoint(x: dotRect.midX, y: dotRect.maxY))
        )
    }

    private static func prismSpectrumColor(at t: Double) -> (r: Double, g: Double, b: Double) {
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
}

// MARK: - 1:1 Undeformed Thumb Vector Icons

private struct PrimaryColumnWidthPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        let leftMargin = rect.minX + 0.8
        let rightMargin = rect.maxX - 0.8
        p.move(to: CGPoint(x: leftMargin, y: rect.minY + 0.8))
        p.addLine(to: CGPoint(x: leftMargin, y: rect.maxY - 0.8))
        p.move(to: CGPoint(x: rightMargin, y: rect.minY + 0.8))
        p.addLine(to: CGPoint(x: rightMargin, y: rect.maxY - 0.8))

        let arrowLeft = leftMargin + 2.4
        let arrowRight = rightMargin - 2.4
        p.move(to: CGPoint(x: arrowLeft + 0.3, y: midY))
        p.addLine(to: CGPoint(x: arrowRight - 0.3, y: midY))
        p.move(to: CGPoint(x: arrowLeft + 1.9, y: midY - 1.9))
        p.addLine(to: CGPoint(x: arrowLeft, y: midY))
        p.addLine(to: CGPoint(x: arrowLeft + 1.9, y: midY + 1.9))
        p.move(to: CGPoint(x: arrowRight - 1.9, y: midY - 1.9))
        p.addLine(to: CGPoint(x: arrowRight, y: midY))
        p.addLine(to: CGPoint(x: arrowRight - 1.9, y: midY + 1.9))
        return p
    }
}

private struct HorizontalExpandArrowPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let midY = rect.midY
        let left = rect.minX + 1.2
        let right = rect.maxX - 1.2
        let headW = min(2.8, rect.width * 0.25)
        let headH = min(2.7, rect.height * 0.36)
        p.move(to: CGPoint(x: left + 0.4, y: midY))
        p.addLine(to: CGPoint(x: right - 0.4, y: midY))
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
        let top = rect.minY + 1.2
        let bot = rect.maxY - 1.2
        let headW = min(2.7, rect.width * 0.36)
        let headH = min(2.8, rect.height * 0.25)
        p.move(to: CGPoint(x: midX, y: top + 0.4))
        p.addLine(to: CGPoint(x: midX, y: bot - 0.4))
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
        let ir = radius * innerRatio
        p.move(to: CGPoint(x: c.x, y: c.y - radius))
        p.addQuadCurve(to: CGPoint(x: c.x + radius, y: c.y), control: CGPoint(x: c.x + ir, y: c.y - ir))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + radius), control: CGPoint(x: c.x + ir, y: c.y + ir))
        p.addQuadCurve(to: CGPoint(x: c.x - radius, y: c.y), control: CGPoint(x: c.x - ir, y: c.y + ir))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - radius), control: CGPoint(x: c.x - ir, y: c.y - ir))
        p.closeSubpath()
        return p
    }
}

struct ThumbParameterIcon: View {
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
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.96))
                .frame(width: 16, height: 14)

        case .primaryTextWidth:
            PrimaryColumnWidthPath()
                .stroke(Color.white.opacity(0.96), style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
                .frame(width: 13.5, height: 9.0)

        case .panelWidth:
            HorizontalExpandArrowPath()
                .stroke(Color.white.opacity(0.96), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                .frame(width: 12.5, height: 8.5)

        case .panelHeight:
            VerticalExpandArrowPath()
                .stroke(Color.white.opacity(0.96), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                .frame(width: 8.5, height: 12.5)

        case .backgroundOpacity:
            ZStack {
                RoundedRectangle(cornerRadius: 1.6, style: .continuous)
                    .fill(Color.white.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 1.6, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.56), lineWidth: 1.0)
                    )
                    .frame(width: 7.2, height: 7.2)
                    .offset(x: 1.8, y: 1.8)

                RoundedRectangle(cornerRadius: 1.6, style: .continuous)
                    .fill(Color.white.opacity(0.20 + 0.72 * norm))
                    .overlay(
                        RoundedRectangle(cornerRadius: 1.6, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.96), lineWidth: 1.2)
                    )
                    .frame(width: 7.2, height: 7.2)
                    .offset(x: -1.8, y: -1.8)
            }
            .frame(width: 12.5, height: 12.5)

        case .glowIntensity:
            ZStack {
                switch sparkleTier {
                case .off:
                    Circle()
                        .strokeBorder(Color.white.opacity(0.54), lineWidth: 1.2)
                        .frame(width: 8.4, height: 8.4)
                    Path { p in
                        p.move(to: CGPoint(x: 2.2, y: 10.3))
                        p.addLine(to: CGPoint(x: 10.3, y: 2.2))
                    }
                    .stroke(Color.white.opacity(0.84), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))

                case .subtle:
                    SparkleStarShape(center: CGPoint(x: 6.25, y: 6.25), radius: 4.3, innerRatio: 0.25)
                        .fill(Color.white.opacity(0.94))

                case .radiant:
                    SparkleStarShape(center: CGPoint(x: 5.2, y: 6.8), radius: 4.1, innerRatio: 0.24)
                        .fill(Color.white)
                    SparkleStarShape(center: CGPoint(x: 10.0, y: 3.2), radius: 2.0, innerRatio: 0.28)
                        .fill(Color(red: 0.90, green: 0.87, blue: 1.0))
                    SparkleStarShape(center: CGPoint(x: 10.2, y: 9.5), radius: 1.35, innerRatio: 0.30)
                        .fill(Color(red: 0.78, green: 0.93, blue: 1.0))
                }
            }
            .frame(width: 12.5, height: 12.5)
        }
    }
}

// MARK: - Pure-SwiftUI Fallback Thumb

struct PureSwiftUILiquidGlassThumb: View {
    let thumbW: CGFloat
    let thumbH: CGFloat
    let speedNorm: Double

    var body: some View {
        let outerR = min(thumbW, thumbH) * 0.38
        let inset: CGFloat = 6.5
        let innerW = max(9.0, thumbW - inset)
        let innerH = max(9.0, thumbH - inset)
        let innerR = min(innerW, innerH) * 0.36

        ZStack {
            RoundedRectangle(cornerRadius: outerR, style: .continuous)
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.srgbHex(0x8894A4, opacity: 0.55), location: 0.0),
                            .init(color: ObsidianGlassPalette.srgbHex(0x232830, opacity: 0.85), location: 0.45),
                            .init(color: ObsidianGlassPalette.srgbHex(0x6E7989, opacity: 0.55), location: 1.0)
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
                                    .init(color: ObsidianGlassPalette.srgbHex(0x2A3038), location: 0.00),
                                    .init(color: .white, location: 0.125),
                                    .init(color: ObsidianGlassPalette.srgbHex(0x2568AB, opacity: 0.55 + 0.35 * speedNorm), location: 0.25),
                                    .init(color: .white, location: 0.375),
                                    .init(color: ObsidianGlassPalette.srgbHex(0xC17E77, opacity: 0.50 + 0.35 * speedNorm), location: 0.50),
                                    .init(color: .white, location: 0.625),
                                    .init(color: ObsidianGlassPalette.srgbHex(0x2568AB, opacity: 0.55 + 0.35 * speedNorm), location: 0.75),
                                    .init(color: .white, location: 0.875),
                                    .init(color: ObsidianGlassPalette.srgbHex(0x2A3038), location: 1.00)
                                ],
                                center: .center
                            ),
                            lineWidth: 1.55
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: outerR, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.40), lineWidth: 0.65)
                )
                .shadow(color: Color.black.opacity(0.52), radius: 3.5, x: 0.0, y: 1.8)

            RoundedRectangle(cornerRadius: innerR + 0.75, style: .continuous)
                .fill(ObsidianGlassPalette.srgbHex(0x131518))
                .frame(width: innerW + 1.8, height: innerH + 1.8)

            RoundedRectangle(cornerRadius: innerR, style: .continuous)
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.srgbHex(0x73787C), location: 0.0),
                            .init(color: ObsidianGlassPalette.srgbHex(0x474B50), location: 0.45),
                            .init(color: ObsidianGlassPalette.srgbHex(0x393C40), location: 0.82),
                            .init(color: ObsidianGlassPalette.srgbHex(0x3F4449), location: 1.0)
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
