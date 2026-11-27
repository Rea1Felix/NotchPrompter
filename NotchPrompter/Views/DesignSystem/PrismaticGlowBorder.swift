import SwiftUI

/// Precomputed 720-sample optical spectrum light map for the 5-second orbital prismatic glow.
///
/// Kept in the DesignSystem API alongside `PrismaticGlow.metal` for spectrum queries
/// and unbundled fallback rendering.
public struct SpectralLightMap: Sendable {
    public static let resolution = 720
    public static let defaultSpeed: Double = 0.2 // 1 orbit every 5 seconds

    public struct Sample: Sendable {
        public let r: Double
        public let g: Double
        public let b: Double
        public let intensity: Double // 0...1.5
        public let whiteCore: Double // 0...1

        public init(r: Double, g: Double, b: Double, intensity: Double, whiteCore: Double) {
            self.r = r
            self.g = g
            self.b = b
            self.intensity = intensity
            self.whiteCore = whiteCore
        }
    }

    public static let shared = SpectralLightMap()

    private let table: [Sample]

    private init() {
        var entries: [Sample] = []
        entries.reserveCapacity(Self.resolution)

        for index in 0..<Self.resolution {
            let u = Double(index) / Double(Self.resolution)
            entries.append(Self.synthesizeSample(at: u))
        }
        self.table = entries
    }

    public func sample(at normalizedPosition: Double) -> Sample {
        var u = normalizedPosition.truncatingRemainder(dividingBy: 1.0)
        if u < 0 { u += 1.0 }

        let scaled = u * Double(Self.resolution)
        let i0 = Int(scaled) % Self.resolution
        let i1 = (i0 + 1) % Self.resolution
        let frac = scaled - floor(scaled)

        let a = table[i0]
        let b = table[i1]

        return Sample(
            r: a.r + (b.r - a.r) * frac,
            g: a.g + (b.g - a.g) * frac,
            b: a.b + (b.b - a.b) * frac,
            intensity: a.intensity + (b.intensity - a.intensity) * frac,
            whiteCore: a.whiteCore + (b.whiteCore - a.whiteCore) * frac
        )
    }

    // MARK: - Spectral Synthesis

    private static func synthesizeSample(at u: Double) -> Sample {
        let d = u <= 0.5 ? u : u - 1.0
        let absD = abs(d)
        let theta = u * 2.0 * Double.pi

        let whiteCore = clamp01(exp(-pow(absD / 0.036, 2.0)))
        let crestEnvelope = exp(-pow(absD / 0.155, 2.0))
        let dOpp = abs(u - 0.50)
        let counterEnvelope = exp(-pow(dOpp / 0.150, 2.0))

        let waveA = sin(theta * 9.0)
        let waveB = cos(theta * 15.0)
        let organicWave = 0.58 * waveA + 0.42 * waveB
        let sparkMask = crestEnvelope * (1.0 - 0.70 * whiteCore)

        let pureWhite = (1.000, 0.992, 1.000)
        let electricBlue = (0.231, 0.510, 0.965)   // #3B82F6
        let luminousCyan = (0.133, 0.827, 0.933)   // #22D3EE
        let solarYellow = (0.992, 0.878, 0.278)    // #FDE047
        let radiantOrange = (0.984, 0.573, 0.235)  // #FB923C
        let vividMagenta = (0.910, 0.475, 0.976)   // #E879F9
        let softLilac = (0.753, 0.518, 0.988)      // #C084FC

        let wingColor: (Double, Double, Double)
        let wNorm = min(1.0, absD / 0.26)
        if d >= 0 {
            if wNorm < 0.22 {
                wingColor = lerpRGB(pureWhite, solarYellow, t: wNorm / 0.22)
            } else if wNorm < 0.48 {
                wingColor = lerpRGB(solarYellow, radiantOrange, t: (wNorm - 0.22) / 0.26)
            } else if wNorm < 0.76 {
                wingColor = lerpRGB(radiantOrange, vividMagenta, t: (wNorm - 0.48) / 0.28)
            } else {
                wingColor = lerpRGB(vividMagenta, softLilac, t: (wNorm - 0.76) / 0.24)
            }
        } else {
            if wNorm < 0.22 {
                wingColor = lerpRGB(pureWhite, luminousCyan, t: wNorm / 0.22)
            } else if wNorm < 0.48 {
                wingColor = lerpRGB(luminousCyan, electricBlue, t: (wNorm - 0.22) / 0.26)
            } else if wNorm < 0.76 {
                wingColor = lerpRGB(electricBlue, vividMagenta, t: (wNorm - 0.48) / 0.28)
            } else {
                wingColor = lerpRGB(vividMagenta, softLilac, t: (wNorm - 0.76) / 0.24)
            }
        }

        let counterMix = clamp01(0.5 + 0.35 * sin(theta * 3.0))
        let counterRGB = lerpRGB(luminousCyan, vividMagenta, t: counterMix)

        let ambientWeight = 0.008
        let counterWeight = 0.045 * counterEnvelope
        let crestWeight = crestEnvelope * 1.05
        let weightSum = max(1e-5, ambientWeight + counterWeight + crestWeight)

        var r = (softLilac.0 * ambientWeight + counterRGB.0 * counterWeight + wingColor.0 * crestWeight) / weightSum
        var g = (electricBlue.1 * ambientWeight + counterRGB.1 * counterWeight + wingColor.1 * crestWeight) / weightSum
        var b = (softLilac.2 * ambientWeight + counterRGB.2 * counterWeight + wingColor.2 * crestWeight) / weightSum

        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        r = luma + (r - luma) * 0.76
        g = luma + (g - luma) * 0.76
        b = luma + (b - luma) * 0.76

        r += sparkMask * (0.06 * waveA - 0.03 * waveB)
        g += sparkMask * (0.05 * waveB + 0.03 * waveA)
        b += sparkMask * (0.06 * waveB - 0.03 * waveA)

        let coreLift = 0.74 * whiteCore
        r = clamp01(r + (1.0 - r) * coreLift)
        g = clamp01(g + (1.0 - g) * coreLift)
        b = clamp01(b + (1.0 - b) * coreLift)

        let baseIntensity = 0.008 + 0.035 * counterEnvelope + 0.78 * crestEnvelope + 0.14 * whiteCore
        let sparkModulation = max(0.0, organicWave) * sparkMask * 0.08
        let totalIntensity = min(1.5, max(0.0, baseIntensity + sparkModulation))

        return Sample(r: r, g: g, b: b, intensity: totalIntensity, whiteCore: whiteCore)
    }

    private static func lerpRGB(
        _ a: (Double, Double, Double),
        _ b: (Double, Double, Double),
        t: Double
    ) -> (Double, Double, Double) {
        let clamped = clamp01(t)
        return (
            a.0 + (b.0 - a.0) * clamped,
            a.1 + (b.1 - a.1) * clamped,
            a.2 + (b.2 - a.2) * clamped
        )
    }

    private static func clamp01(_ value: Double) -> Double {
        min(1.0, max(0.0, value))
    }
}

// MARK: - Metal Shader Resolver

private enum PrismaticShaderProvider {
    struct CachedShaders: Sendable {
        let under: ShaderFunction
        let over: ShaderFunction
        let unified: ShaderFunction
    }

    static let cachedShaders: CachedShaders? = {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib")
            ?? Bundle.main.url(forResource: "PrismaticGlow", withExtension: "metallib")
        else {
            return nil
        }
        let library = ShaderLibrary(url: url)
        return CachedShaders(
            under: library.prismaticGlowUnder,
            over: library.prismaticGlowOver,
            unified: library.prismaticGlowUnified
        )
    }()
}

// MARK: - 4-Layer Native Metal Optical Glow Container

/// Wraps any `content()` view with a `NotchFusedShape` fill surface and a native 120Hz
/// GPU Metal fragment shader (`PrismaticGlow.metal`) rendering an analytical SDF
/// 4-layer (`24px`, `9px`, `2px`, `0px`) orbital prismatic glow with uniform arc-length
/// motion and IGN film dithering.
public struct PrismaticGlowContainer<Content: View>: View {
    private let shape: NotchFusedShape
    private let fillColor: Color
    private let glowIntensity: Double
    private let speed: Double
    private let isActive: Bool
    private let audioBoost: Double
    private let pulseTrigger: Int
    private let manualPhase: Double?
    private let showTopSheen: Bool
    private let glowBleedPadding: CGFloat
    private let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.self) private var environment
    @State private var pulseEndDate: Date?
    @State private var animationOrigin = Date.now

    public init(
        shape: NotchFusedShape,
        fillColor: Color = .black,
        glowIntensity: Double = 1.0,
        speed: Double = SpectralLightMap.defaultSpeed,
        isActive: Bool = true,
        audioBoost: Double = 0.0,
        pulseTrigger: Int = 0,
        manualPhase: Double? = nil,
        showTopSheen: Bool = true,
        glowBleedPadding: CGFloat = 32,
        @ViewBuilder content: () -> Content
    ) {
        self.shape = shape
        self.fillColor = fillColor
        self.glowIntensity = glowIntensity
        self.speed = speed
        self.isActive = isActive
        self.audioBoost = audioBoost
        self.pulseTrigger = pulseTrigger
        self.manualPhase = manualPhase
        self.showTopSheen = showTopSheen
        self.glowBleedPadding = glowBleedPadding
        self.content = content()
    }

    private var hasGlowEnabled: Bool {
        glowIntensity > 0.001
    }

    private var isPulsing: Bool {
        pulseEndDate != nil
    }

    private var shouldRunTimeline: Bool {
        hasGlowEnabled && ((isActive && manualPhase == nil && !reduceMotion) || isPulsing)
    }

    private var opticalSideMargin: CGFloat {
        max(40, glowBleedPadding)
    }

    private var opticalTopMargin: CGFloat {
        shape.docked ? 0 : opticalSideMargin
    }

    public var body: some View {
        content
            .background {
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height

                    if w > 1, h > 1 {
                        let resolvedFill = fillColor.resolve(in: environment)
                        let underSide = opticalSideMargin
                        let underTop = opticalTopMargin
                        let underW = w + underSide * 2
                        let underH = h + underTop + underSide
                        let underCenterY = (h + underSide - underTop) * 0.5

                        if hasGlowEnabled,
                           let shaders = PrismaticShaderProvider.cachedShaders,
                           resolvedFill.opacity >= 0.99 {
                            ZStack {
                                // Static shaped surface fallback for CPU snapshot APIs (e.g. NSHostingView.cacheDisplay)
                                // that skip GPU colorEffect; occluded cleanly by opaque interior in live Metal renders.
                                PrismaticSurfaceFillView(
                                    shape: shape,
                                    fillColor: fillColor,
                                    showTopSheen: showTopSheen,
                                    isActive: isActive,
                                    size: CGSize(width: w, height: h)
                                )
                                .equatable()

                                PrismaticUnifiedTimelineLayer(
                                    shader: shaders.unified,
                                    cardRect: CGRect(x: underSide, y: underTop, width: w, height: h),
                                    shape: shape,
                                    fillColor: resolvedFill,
                                    showTopSheen: showTopSheen,
                                    glowIntensity: glowIntensity,
                                    speed: speed,
                                    isActive: isActive,
                                    audioBoost: audioBoost,
                                    manualPhase: manualPhase,
                                    reduceMotion: reduceMotion,
                                    shouldRunTimeline: shouldRunTimeline,
                                    pulseEndDate: pulseEndDate,
                                    animationOrigin: animationOrigin
                                )
                                .frame(width: underW, height: underH)
                                .position(x: w * 0.5, y: underCenterY)
                            }
                        } else if hasGlowEnabled {
                            TimelineView(.animation(minimumInterval: 1.0 / 36.0, paused: !shouldRunTimeline)) { timeline in
                                let phase = resolvedPhase(at: timeline.date)
                                let scale = resolvedScale(at: timeline.date)
                                let timeSeconds = manualPhase != nil
                                    ? 0.0
                                    : max(0.0, timeline.date.timeIntervalSince(animationOrigin))

                                unifiedOpticalStack(
                                    width: w,
                                    height: h,
                                    phase: phase,
                                    scale: scale,
                                    timeSeconds: timeSeconds
                                )
                            }
                        } else {
                            PrismaticSurfaceFillView(
                                shape: shape,
                                fillColor: fillColor,
                                showTopSheen: showTopSheen,
                                isActive: false,
                                size: CGSize(width: w, height: h)
                            )
                            .equatable()
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .onChange(of: pulseTrigger) { _, _ in
                guard hasGlowEnabled, !reduceMotion else { return }
                pulseEndDate = Date.now.addingTimeInterval(0.45)
            }
            .task(id: pulseEndDate) {
                guard let targetEnd = pulseEndDate else { return }
                let remaining = targetEnd.timeIntervalSinceNow
                if remaining > 0 {
                    try? await Task.sleep(for: .seconds(remaining + 0.02))
                }
                if !Task.isCancelled && pulseEndDate == targetEnd {
                    pulseEndDate = nil
                }
            }
    }

    // MARK: - Unified Synchronized Stack

    @ViewBuilder
    private func unifiedOpticalStack(
        width w: CGFloat,
        height h: CGFloat,
        phase: Double,
        scale: Double,
        timeSeconds: Double
    ) -> some View {
        let underSide = opticalSideMargin
        let underTop = opticalTopMargin
        let underW = w + underSide * 2
        let underH = h + underTop + underSide
        let underCenterY = (h + underSide - underTop) * 0.5

        let overSide: CGFloat = 16
        let overTop: CGFloat = shape.docked ? 0 : overSide
        let overW = w + overSide * 2
        let overH = h + overTop + overSide
        let overCenterY = (h + overSide - overTop) * 0.5

        let cardSize = CGSize(width: w, height: h)
        let cardRect = CGRect(origin: .zero, size: cardSize)

        if let shaders = PrismaticShaderProvider.cachedShaders {
            let resolvedFill = fillColor.resolve(in: environment)
            let radiiArg = Shader.Argument.float4(
                shape.docked ? 1.0 : 0.0,
                Float(shape.topShoulderRadius),
                Float(shape.bottomCornerRadius),
                Float(shape.floatingCornerRadius)
            )

            if resolvedFill.opacity >= 0.99 {
                let unifiedRectArg = Shader.Argument.float4(Float(underSide), Float(underTop), Float(w), Float(h))
                let fillArg = Shader.Argument.float4(
                    resolvedFill.red,
                    resolvedFill.green,
                    resolvedFill.blue,
                    showTopSheen ? 1.0 : 0.0
                )
                let unifiedParamsArg = Shader.Argument.float4(
                    Float(phase),
                    Float(scale),
                    Float(timeSeconds),
                    isActive ? 1.0 : 0.0
                )

                // Single-pass unified GPU Metal shader: zero offscreen blend layers, zero SwiftUI Shape rebuilds
                Rectangle()
                    .fill(Color.black)
                    .frame(width: underW, height: underH)
                    .colorEffect(shaders.unified(unifiedRectArg, radiiArg, fillArg, unifiedParamsArg))
                    .position(x: w * 0.5, y: underCenterY)
            } else {
                let underRectArg = Shader.Argument.float4(Float(underSide), Float(underTop), Float(w), Float(h))
                let overRectArg = Shader.Argument.float4(Float(overSide), Float(overTop), Float(w), Float(h))
                let underArgs = Shader.Argument.float4(Float(phase), Float(scale), Float(timeSeconds), 0.0)
                let overArgs = Shader.Argument.float4(Float(phase), Float(scale), Float(timeSeconds), 1.0)

                ZStack {
                    Rectangle()
                        .fill(Color.black.opacity(0.004))
                        .frame(width: underW, height: underH)
                        .colorEffect(shaders.under(underRectArg, radiiArg, underArgs))
                        .blendMode(.screen)
                        .position(x: w * 0.5, y: underCenterY)

                    PrismaticSurfaceFillView(
                        shape: shape,
                        fillColor: fillColor,
                        showTopSheen: showTopSheen,
                        isActive: isActive,
                        size: cardSize
                    )
                    .equatable()

                    Rectangle()
                        .fill(Color.black.opacity(0.004))
                        .frame(width: overW, height: overH)
                        .colorEffect(shaders.over(overRectArg, radiiArg, overArgs))
                        .blendMode(.screen)
                        .position(x: w * 0.5, y: overCenterY)
                }
            }
        } else {
            // Unbundled fallback when no default.metallib is attached
            ZStack {
                PrismaticSurfaceFillView(
                    shape: shape,
                    fillColor: fillColor,
                    showTopSheen: showTopSheen,
                    isActive: isActive,
                    size: cardSize
                )
                .equatable()
                fallbackContourLayer(rect: cardRect, phase: phase, scale: scale)
            }
        }
    }

    // MARK: - Layer 3: Fallback Contour

    private func fallbackContourLayer(rect: CGRect, phase: Double, scale: Double) -> some View {
        let s0 = SpectralLightMap.shared.sample(at: phase)
        let s1 = SpectralLightMap.shared.sample(at: phase + 0.25)
        let s2 = SpectralLightMap.shared.sample(at: phase + 0.50)
        let s3 = SpectralLightMap.shared.sample(at: phase + 0.75)
        let alpha = min(0.75, 0.42 * scale)
        let grad = AngularGradient(
            colors: [
                Color(red: s0.r, green: s0.g, blue: s0.b).opacity(alpha),
                Color(red: s1.r, green: s1.g, blue: s1.b).opacity(alpha * 0.40),
                Color(red: s2.r, green: s2.g, blue: s2.b).opacity(alpha * 0.22),
                Color(red: s3.r, green: s3.g, blue: s3.b).opacity(alpha * 0.40),
                Color(red: s0.r, green: s0.g, blue: s0.b).opacity(alpha)
            ],
            center: .center
        )
        return shape.glowContourPath(in: rect)
            .stroke(grad, style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
            .blendMode(.screen)
    }

    // MARK: - Timing & Intensity Helpers

    private func resolvedPhase(at date: Date) -> Double {
        if let manualPhase {
            return manualPhase
        }
        if reduceMotion || !isActive {
            return 0.08
        }
        let raw = (date.timeIntervalSinceReferenceDate * speed).truncatingRemainder(dividingBy: 1.0)
        return raw < 0 ? raw + 1.0 : raw
    }

    private func resolvedScale(at date: Date) -> Double {
        guard hasGlowEnabled else { return 0 }
        let activeFactor = isActive ? 1.0 : 0.42
        var pulseBoost = 0.0
        if let pulseEndDate {
            let remaining = max(0.0, pulseEndDate.timeIntervalSince(date))
            if remaining > 0 {
                let normalized = min(1.0, remaining / 0.45)
                pulseBoost = 0.22 * pow(normalized, 1.5)
            }
        }
        let clampedAudio = max(0.0, min(1.0, audioBoost)) * min(1.0, glowIntensity) * 0.28
        return max(0.0, glowIntensity * activeFactor + pulseBoost + clampedAudio)
    }
}

// MARK: - Hero CTA Button

/// Pitch-black pill CTA button featuring a stationary lilac sparkle and orbiting
/// 4-layer rainbow glow that casts soft atmospheric light onto the surrounding studio panel.
public struct GlowingAIActionButton: View {
    private let title: String
    private let subtitle: String?
    private let isActive: Bool
    private let isLoading: Bool
    private let isDisabled: Bool
    private let glowIntensity: Double
    private let manualPhase: Double?
    private let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(
        title: String,
        subtitle: String? = nil,
        isActive: Bool = true,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        glowIntensity: Double = 1.0,
        manualPhase: Double? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isActive = isActive
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.glowIntensity = glowIntensity
        self.manualPhase = manualPhase
        self.action = action
    }

    public var body: some View {
        let effectiveGlow = glowIntensity <= 0.001
            ? 0.0
            : (isDisabled ? glowIntensity * 0.22 : glowIntensity)
        let glowActive = isActive && !isDisabled && glowIntensity > 0.001
        // Orbit smoothly only on hover or loading; hold calm static phase at rest (0% idle CPU).
        let effectiveManualPhase: Double? = manualPhase ?? ((glowActive && (isHovered || isLoading)) ? nil : 0.14)
        let iceWhite = Color(.sRGB, red: 247.0 / 255.0, green: 254.0 / 255.0, blue: 255.0 / 255.0)
        let iceSilver = Color(.sRGB, red: 194.0 / 255.0, green: 202.0 / 255.0, blue: 217.0 / 255.0)

        Button(action: action) {
            PrismaticGlowContainer(
                shape: NotchFusedShape(docked: false, floatingCornerRadius: 14),
                fillColor: Color(.sRGB, red: 0.04, green: 0.043, blue: 0.05),
                glowIntensity: effectiveGlow,
                isActive: glowActive,
                manualPhase: effectiveManualPhase,
                showTopSheen: false,
                glowBleedPadding: 40
            ) {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .tint(iceWhite)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(iceWhite.opacity(isDisabled ? 0.40 : 0.98))
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(iceWhite.opacity(isDisabled ? 0.42 : 0.98))

                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(iceSilver.opacity(isDisabled ? 0.28 : 0.70))
                        }
                    }
                }
                .padding(.horizontal, 19)
                .padding(.vertical, subtitle == nil ? 10.5 : 8.5)
                .background {
                    GlowingHeroLiquidGlassOverlay(
                        cornerRadius: 14,
                        isHovered: isHovered,
                        isDisabled: isDisabled
                    )
                    .equatable()
                }
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .buttonStyle(
            GlowingPillButtonStyle(
                isHovered: isHovered,
                isDisabled: isDisabled,
                reduceMotion: reduceMotion
            )
        )
        .disabled(isDisabled || isLoading)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityLabel(subtitle.map { "\(title)，\($0)" } ?? title)
    }
}

private struct GlowingHeroLiquidGlassOverlay: View, Equatable {
    let cornerRadius: CGFloat
    let isHovered: Bool
    let isDisabled: Bool

    nonisolated static func == (lhs: GlowingHeroLiquidGlassOverlay, rhs: GlowingHeroLiquidGlassOverlay) -> Bool {
        lhs.cornerRadius == rhs.cornerRadius
            && lhs.isHovered == rhs.isHovered
            && lhs.isDisabled == rhs.isDisabled
    }

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let grooveInset: CGFloat = 1.6
        let satinInset: CGFloat = 2.7
        let grooveShape = RoundedRectangle(cornerRadius: max(4.0, cornerRadius - grooveInset), style: .continuous)
        let satinShape = RoundedRectangle(cornerRadius: max(4.0, cornerRadius - satinInset), style: .continuous)
        let hoverBoost = (isHovered && !isDisabled) ? 0.14 : 0.0

        ZStack {
            grooveShape
                .fill(Color(.sRGB, red: 9.0 / 255.0, green: 10.0 / 255.0, blue: 12.0 / 255.0))
                .padding(grooveInset)

            satinShape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(
                                color: isHovered && !isDisabled
                                    ? Color(.sRGB, red: 0.44, green: 0.47, blue: 0.52)
                                    : Color(.sRGB, red: 101.0 / 255.0, green: 106.0 / 255.0, blue: 111.0 / 255.0),
                                location: 0.0
                            ),
                            .init(color: Color(.sRGB, red: 51.0 / 255.0, green: 54.0 / 255.0, blue: 59.0 / 255.0), location: 0.52),
                            .init(color: Color(.sRGB, red: 59.0 / 255.0, green: 64.0 / 255.0, blue: 70.0 / 255.0), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    satinShape
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(isDisabled ? 0.08 : 0.22), location: 0.0),
                                    .init(color: Color.clear, location: 0.45),
                                    .init(color: Color.white.opacity(0.06), location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                )
                .padding(satinInset)

            // Translucent outer crystal bevel rim with ±45° Fresnel diagonal corner catchlights
            outerShape
                .strokeBorder(
                    AngularGradient(
                        stops: [
                            .init(color: Color(.sRGB, red: 0.24, green: 0.27, blue: 0.31, opacity: isDisabled ? 0.35 : 0.72), location: 0.00),
                            .init(color: Color.white.opacity(isDisabled ? 0.28 : 0.88 + min(0.12, hoverBoost)), location: 0.125),
                            .init(color: Color(.sRGB, red: 0.18, green: 0.44, blue: 0.70, opacity: isDisabled ? 0.22 : 0.56 + hoverBoost), location: 0.25),
                            .init(color: Color.white.opacity(isDisabled ? 0.18 : 0.58 + hoverBoost), location: 0.375),
                            .init(color: Color(.sRGB, red: 0.76, green: 0.49, blue: 0.47, opacity: isDisabled ? 0.18 : 0.45 + hoverBoost), location: 0.50),
                            .init(color: Color.white.opacity(isDisabled ? 0.28 : 0.88 + min(0.12, hoverBoost)), location: 0.625),
                            .init(color: Color(.sRGB, red: 0.18, green: 0.44, blue: 0.70, opacity: isDisabled ? 0.22 : 0.56 + hoverBoost), location: 0.75),
                            .init(color: Color.white.opacity(isDisabled ? 0.18 : 0.58 + hoverBoost), location: 0.875),
                            .init(color: Color(.sRGB, red: 0.24, green: 0.27, blue: 0.31, opacity: isDisabled ? 0.35 : 0.72), location: 1.00)
                        ],
                        center: .center
                    ),
                    lineWidth: 1.45
                )
        }
    }
}

private struct GlowingPillButtonStyle: ButtonStyle {
    let isHovered: Bool
    let isDisabled: Bool
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && !isDisabled && !reduceMotion
        let hovered = isHovered && !isDisabled && !reduceMotion
        configuration.label
            .scaleEffect(
                x: pressed ? 1.022 : (hovered ? 1.008 : 1.0),
                y: pressed ? 0.972 : (hovered ? 1.008 : 1.0)
            )
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isHovered)
    }
}

private struct PrismaticSurfaceFillView: View, Equatable {
    let shape: NotchFusedShape
    let fillColor: Color
    let showTopSheen: Bool
    let isActive: Bool
    let size: CGSize

    nonisolated static func == (lhs: PrismaticSurfaceFillView, rhs: PrismaticSurfaceFillView) -> Bool {
        lhs.shape.docked == rhs.shape.docked
            && lhs.shape.topShoulderRadius == rhs.shape.topShoulderRadius
            && lhs.shape.bottomCornerRadius == rhs.shape.bottomCornerRadius
            && lhs.shape.floatingCornerRadius == rhs.shape.floatingCornerRadius
            && lhs.shape.insetAmount == rhs.shape.insetAmount
            && lhs.fillColor == rhs.fillColor
            && lhs.showTopSheen == rhs.showTopSheen
            && lhs.isActive == rhs.isActive
            && lhs.size == rhs.size
    }

    var body: some View {
        let rect = CGRect(origin: .zero, size: size)
        ZStack {
            shape.fill(fillColor)

            if showTopSheen {
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.07), location: 0.0),
                            .init(color: Color.white.opacity(0.02), location: 0.22),
                            .init(color: Color.clear, location: 0.42),
                            .init(color: Color.clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }

            shape.glowContourPath(in: rect)
                .stroke(
                    Color.white.opacity(isActive ? 0.10 : 0.14),
                    style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round)
                )
        }
    }
}

private struct PrismaticUnifiedTimelineLayer: View {
    let shader: ShaderFunction
    let cardRect: CGRect
    let shape: NotchFusedShape
    let fillColor: Color.Resolved
    let showTopSheen: Bool
    let glowIntensity: Double
    let speed: Double
    let isActive: Bool
    let audioBoost: Double
    let manualPhase: Double?
    let reduceMotion: Bool
    let shouldRunTimeline: Bool
    let pulseEndDate: Date?
    let animationOrigin: Date

    var body: some View {
        let rectArg = Shader.Argument.float4(
            Float(cardRect.origin.x),
            Float(cardRect.origin.y),
            Float(cardRect.width),
            Float(cardRect.height)
        )
        let radiiArg = Shader.Argument.float4(
            shape.docked ? 1.0 : 0.0,
            Float(shape.topShoulderRadius),
            Float(shape.bottomCornerRadius),
            Float(shape.floatingCornerRadius)
        )
        let fillArg = Shader.Argument.float4(
            fillColor.red,
            fillColor.green,
            fillColor.blue,
            showTopSheen ? 1.0 : 0.0
        )

        TimelineView(.animation(minimumInterval: 1.0 / 36.0, paused: !shouldRunTimeline)) { timeline in
            let phase: Double = {
                if let manualPhase { return manualPhase }
                if reduceMotion || !isActive { return 0.08 }
                let raw = (timeline.date.timeIntervalSinceReferenceDate * speed).truncatingRemainder(dividingBy: 1.0)
                return raw < 0 ? raw + 1.0 : raw
            }()
            let scale: Double = {
                guard glowIntensity > 0.001 else { return 0 }
                let activeFactor = isActive ? 1.0 : 0.42
                var pulseBoost = 0.0
                if let pulseEndDate {
                    let remaining = max(0.0, pulseEndDate.timeIntervalSince(timeline.date))
                    if remaining > 0 {
                        pulseBoost = 0.22 * pow(min(1.0, remaining / 0.45), 1.5)
                    }
                }
                let clampedAudio = max(0.0, min(1.0, audioBoost)) * min(1.0, glowIntensity) * 0.28
                return max(0.0, glowIntensity * activeFactor + pulseBoost + clampedAudio)
            }()
            let timeSeconds = manualPhase != nil
                ? 0.0
                : max(0.0, timeline.date.timeIntervalSince(animationOrigin))
            let paramsArg = Shader.Argument.float4(
                Float(phase),
                Float(scale),
                Float(timeSeconds),
                isActive ? 1.0 : 0.0
            )

            Rectangle()
                .fill(Color.black.opacity(0.004))
                .colorEffect(shader(rectArg, radiiArg, fillArg, paramsArg))
        }
    }
}
