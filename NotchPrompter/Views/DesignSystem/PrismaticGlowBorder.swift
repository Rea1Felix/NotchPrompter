import SwiftUI

/// Shared orbital timing and intensity scaling utilities for `PrismaticGlowContainer`.
public enum PrismaticGlowTiming {
    public static let defaultSpeed: Double = 0.2 // 1 orbit every 5 seconds

    public static func phase(
        at date: Date,
        speed: Double,
        isActive: Bool,
        manualPhase: Double?,
        reduceMotion: Bool
    ) -> Double {
        if let manualPhase {
            return manualPhase
        }
        if reduceMotion || !isActive {
            return 0.08
        }
        let raw = (date.timeIntervalSinceReferenceDate * speed).truncatingRemainder(dividingBy: 1.0)
        return raw < 0 ? raw + 1.0 : raw
    }

    public static func scale(
        at date: Date,
        glowIntensity: Double,
        isActive: Bool,
        audioBoost: Double,
        pulseEndDate: Date?
    ) -> Double {
        guard glowIntensity > 0.001 else { return 0 }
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

// MARK: - 4-Layer Native Metal Optical Glow Container

/// Wraps any `content()` view with a `NotchFusedShape` fill surface and a GPU Metal fragment
/// shader (`PrismaticGlow.metal`) rendering an analytical SDF 4-layer (`24px`, `9px`, `2px`, `0px`)
/// orbital prismatic glow with uniform arc-length motion and IGN film dithering.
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
        speed: Double = PrismaticGlowTiming.defaultSpeed,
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
                           let unifiedShader = MetalShaderRegistry.prismaticUnified {
                            let unifiedLayer = PrismaticUnifiedTimelineLayer(
                                shader: unifiedShader,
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

                            if resolvedFill.opacity >= 0.99 {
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

                                    unifiedLayer
                                }
                            } else {
                                unifiedLayer
                            }
                        } else if hasGlowEnabled {
                            TimelineView(.animation(minimumInterval: 1.0 / 36.0, paused: !shouldRunTimeline)) { timeline in
                                let phase = PrismaticGlowTiming.phase(
                                    at: timeline.date,
                                    speed: speed,
                                    isActive: isActive,
                                    manualPhase: manualPhase,
                                    reduceMotion: reduceMotion
                                )
                                let scale = PrismaticGlowTiming.scale(
                                    at: timeline.date,
                                    glowIntensity: glowIntensity,
                                    isActive: isActive,
                                    audioBoost: audioBoost,
                                    pulseEndDate: pulseEndDate
                                )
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

    // MARK: - Optical Fallback & Split-Pass Stack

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

        if let underShader = MetalShaderRegistry.prismaticUnder,
           let overShader = MetalShaderRegistry.prismaticOver {
            let radiiArg = Shader.Argument.float4(
                shape.docked ? 1.0 : 0.0,
                Float(shape.topShoulderRadius),
                Float(shape.bottomCornerRadius),
                Float(shape.floatingCornerRadius)
            )
            let underRectArg = Shader.Argument.float4(Float(underSide), Float(underTop), Float(w), Float(h))
            let overRectArg = Shader.Argument.float4(Float(overSide), Float(overTop), Float(w), Float(h))
            let underArgs = Shader.Argument.float4(Float(phase), Float(scale), Float(timeSeconds), 0.0)
            let overArgs = Shader.Argument.float4(Float(phase), Float(scale), Float(timeSeconds), 1.0)

            ZStack {
                Rectangle()
                    .fill(Color.black.opacity(0.004))
                    .frame(width: underW, height: underH)
                    .colorEffect(underShader(underRectArg, radiiArg, underArgs))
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
                    .colorEffect(overShader(overRectArg, radiiArg, overArgs))
                    .blendMode(.screen)
                    .position(x: w * 0.5, y: overCenterY)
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
        let alpha = min(0.75, 0.42 * scale)
        let grad = AngularGradient(
            stops: [
                .init(color: Color(red: 0.753, green: 0.518, blue: 0.988).opacity(alpha * 0.95), location: 0.00), // Lilac
                .init(color: Color(red: 0.133, green: 0.827, blue: 0.933).opacity(alpha * 0.70), location: 0.17), // Cyan
                .init(color: Color(red: 0.231, green: 0.510, blue: 0.965).opacity(alpha * 0.48), location: 0.34), // Blue
                .init(color: Color(red: 0.992, green: 0.878, blue: 0.278).opacity(alpha * 0.32), location: 0.50), // Yellow
                .init(color: Color(red: 0.984, green: 0.573, blue: 0.235).opacity(alpha * 0.52), location: 0.68), // Orange
                .init(color: Color(red: 0.910, green: 0.475, blue: 0.976).opacity(alpha * 0.80), location: 0.85), // Magenta
                .init(color: Color(red: 0.753, green: 0.518, blue: 0.988).opacity(alpha * 0.95), location: 1.00)
            ],
            center: .center,
            angle: .degrees(phase * 360.0)
        )
        return shape.glowContourPath(in: rect)
            .stroke(grad, style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
            .blendMode(.screen)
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
        let hasSubtitle = (subtitle?.isEmpty == false)
        let cornerRadius = hasSubtitle ? 14.0 : ObsidianGlassMetrics.dockButtonCornerRadius

        Button(action: action) {
            PrismaticGlowContainer(
                shape: NotchFusedShape(docked: false, floatingCornerRadius: cornerRadius),
                fillColor: Color(.sRGB, red: 0.04, green: 0.043, blue: 0.05),
                glowIntensity: effectiveGlow,
                isActive: glowActive,
                manualPhase: effectiveManualPhase,
                showTopSheen: false,
                glowBleedPadding: 40
            ) {
                HStack(spacing: hasSubtitle ? 8 : 6.5) {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .tint(ObsidianGlassPalette.emissiveIce)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: hasSubtitle ? 13.5 : 12.0, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(isDisabled ? 0.40 : 0.98))
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: hasSubtitle ? 13.5 : 12.5, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(isDisabled ? 0.42 : 0.98))

                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(isDisabled ? 0.28 : 0.70))
                        }
                    }
                }
                .padding(.horizontal, hasSubtitle ? 19 : 16)
                .padding(.vertical, hasSubtitle ? 8.5 : 0)
                .frame(height: hasSubtitle ? nil : ObsidianGlassMetrics.dockButtonHeight)
                .background {
                    LiquidGlassCapBackground(
                        cornerRadius: cornerRadius,
                        tone: .satinSlate,
                        isHovered: isHovered,
                        isDisabled: isDisabled,
                        includeOuterShell: false,
                        includeDropShadow: false
                    )
                    .equatable()
                }
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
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
        let fillAlpha = max(Float(0.0), min(Float(1.0), fillColor.opacity))
        let encodedFillW: Float = fillAlpha <= 0.0001 ? 0.0 : (showTopSheen ? fillAlpha : -fillAlpha)
        let fillArg = Shader.Argument.float4(
            fillColor.red,
            fillColor.green,
            fillColor.blue,
            encodedFillW
        )

        TimelineView(.animation(minimumInterval: 1.0 / 36.0, paused: !shouldRunTimeline)) { timeline in
            let phase = PrismaticGlowTiming.phase(
                at: timeline.date,
                speed: speed,
                isActive: isActive,
                manualPhase: manualPhase,
                reduceMotion: reduceMotion
            )
            let scale = PrismaticGlowTiming.scale(
                at: timeline.date,
                glowIntensity: glowIntensity,
                isActive: isActive,
                audioBoost: audioBoost,
                pulseEndDate: pulseEndDate
            )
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
