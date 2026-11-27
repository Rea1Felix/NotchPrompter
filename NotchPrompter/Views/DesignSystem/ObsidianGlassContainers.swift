//
//  ObsidianGlassContainers.swift
//  NotchPrompter
//
//  Structural Obsidian hardware housings: studio cards, recessed script wells,
//  emissive progress bar, brand emblem, and top-bar capsule consoles.
//

import SwiftUI

// MARK: - Machined Obsidian Glass Card

public struct ObsidianGlassCard<Content: View>: View {
    private let cornerRadius: CGFloat
    private let padding: CGFloat
    private let content: Content

    public init(
        cornerRadius: CGFloat = 16,
        padding: CGFloat = 14,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .background {
                ObsidianGlassCardChrome(cornerRadius: cornerRadius)
                    .equatable()
            }
    }
}

private struct ObsidianGlassCardChrome: View, Equatable {
    let cornerRadius: CGFloat

    nonisolated static func == (lhs: ObsidianGlassCardChrome, rhs: ObsidianGlassCardChrome) -> Bool {
        lhs.cornerRadius == rhs.cornerRadius
    }

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: max(4.0, cornerRadius - 1.5), style: .continuous)

        ZStack {
            outerShape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.housingTop, location: 0.0),
                            .init(color: ObsidianGlassPalette.housingMid, location: 0.48),
                            .init(color: ObsidianGlassPalette.housingBottom, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(
                    color: ObsidianGlassPalette.contactShadow.opacity(0.62),
                    radius: 7.0,
                    x: 0.0,
                    y: 3.5
                )

            // Inner 1pt top bevel falloff matching track housing
            innerShape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.innerBevel.opacity(0.68), location: 0.0),
                            .init(color: ObsidianGlassPalette.srgbHex(0x1A1C1E, opacity: 0.18), location: 0.24),
                            .init(color: .clear, location: 0.65),
                            .init(color: ObsidianGlassPalette.hairlineBot.opacity(0.32), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )
                .padding(1.5)

            // Crisp top-weighted 1pt outer specular hairline
            outerShape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.topSpecularHairline, location: 0.0),
                            .init(color: ObsidianGlassPalette.hairlineMid, location: 0.28),
                            .init(color: ObsidianGlassPalette.hairlineSide, location: 0.72),
                            .init(color: ObsidianGlassPalette.hairlineBot, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )
        }
    }
}

// MARK: - Recessed Obsidian Cavity (Well)

public struct ObsidianRecessedWell<Content: View>: View {
    private let cornerRadius: CGFloat
    private let isHighlighted: Bool
    private let content: Content

    public init(
        cornerRadius: CGFloat = 12,
        isHighlighted: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.isHighlighted = isHighlighted
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background {
                ObsidianRecessedWellChrome(
                    cornerRadius: cornerRadius,
                    isHighlighted: isHighlighted
                )
                .equatable()
            }
            .clipShape(shape)
    }
}

private struct ObsidianRecessedWellChrome: View, Equatable {
    let cornerRadius: CGFloat
    let isHighlighted: Bool

    nonisolated static func == (lhs: ObsidianRecessedWellChrome, rhs: ObsidianRecessedWellChrome) -> Bool {
        lhs.cornerRadius == rhs.cornerRadius
            && lhs.isHighlighted == rhs.isHighlighted
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.recessedTop, location: 0.0),
                            .init(color: ObsidianGlassPalette.recessedBottom, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // Subtle top inner cavity shadow
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.contactShadow.opacity(0.65), location: 0.0),
                            .init(color: Color.clear, location: 0.14),
                            .init(color: Color.clear, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            if isHighlighted {
                shape
                    .fill(ObsidianGlassPalette.backlightHigh.opacity(0.20))
                shape
                    .strokeBorder(ObsidianGlassPalette.emissiveSilver.opacity(0.75), lineWidth: 1.25)
            } else {
                shape
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: ObsidianGlassPalette.contactShadow.opacity(0.85), location: 0.0),
                                .init(color: ObsidianGlassPalette.hairlineBot.opacity(0.75), location: 0.50),
                                .init(color: ObsidianGlassPalette.bottomLip.opacity(0.82), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.0
                    )
            }
        }
    }
}

// MARK: - Obsidian Slate-Blue Progress Capsule

public struct ObsidianGlassProgressBar: View {
    private let fraction: Double
    private let height: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(fraction: Double, height: CGFloat = 2.5) {
        self.fraction = min(1.0, max(0.0, fraction))
        self.height = max(2.0, height)
    }

    public var body: some View {
        GeometryReader { proxy in
            let w = max(1.0, proxy.size.width)
            let fillW = fraction > 0.001 ? max(height, w * CGFloat(fraction)) : 0.0

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(ObsidianGlassPalette.recessedTop)
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(ObsidianGlassPalette.bottomLip.opacity(0.45), lineWidth: 0.5)
                    )

                if fillW > 0 {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: ObsidianGlassPalette.backlightLow, location: 0.0),
                                    .init(color: ObsidianGlassPalette.backlightHigh, location: 0.55),
                                    .init(color: ObsidianGlassPalette.emissiveSilver, location: 0.88),
                                    .init(color: ObsidianGlassPalette.emissiveIce, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: fillW, height: height)
                        .shadow(color: ObsidianGlassPalette.emissiveSilver.opacity(0.45), radius: 2.5)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: fraction)
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - Unified Titlebar Obsidian Hardware Controls

/// Sculpted Liquid-Glass brand squircle emblem matching the crystal bevel + satin slate DNA of the sliders.
public struct ObsidianBrandEmblem: View {
    private let systemName: String
    private let size: CGFloat

    public init(systemName: String = "sparkles", size: CGFloat = 24) {
        self.systemName = systemName
        self.size = size
    }

    public var body: some View {
        ZStack {
            LiquidGlassCapBackground(
                cornerRadius: size * 0.30,
                tone: .satinSlate,
                isHovered: false,
                isDisabled: false
            )
            .equatable()

            Image(systemName: systemName)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(ObsidianGlassPalette.emissiveIce)
        }
        .frame(width: size, height: size)
    }
}

/// Continuous machined Obsidian capsule console for grouping related top-bar telemetry & actions
/// at a single unified 26pt hardware height matching the slider track shells below.
public struct ObsidianHeaderConsole<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 0) {
            content
        }
        .frame(height: 26)
        .background {
            ObsidianHeaderConsoleChrome()
                .equatable()
        }
    }
}

private struct ObsidianHeaderConsoleChrome: View, Equatable {
    var body: some View {
        let shape = Capsule(style: .continuous)

        ZStack {
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.housingTop, location: 0.0),
                            .init(color: ObsidianGlassPalette.housingMid, location: 0.50),
                            .init(color: ObsidianGlassPalette.housingBottom, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(
                    color: ObsidianGlassPalette.contactShadow.opacity(0.58),
                    radius: 5.0,
                    x: 0.0,
                    y: 2.5
                )

            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.innerBevel.opacity(0.55), location: 0.0),
                            .init(color: .clear, location: 0.55),
                            .init(color: ObsidianGlassPalette.hairlineBot.opacity(0.30), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
                .padding(1.2)

            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: ObsidianGlassPalette.topSpecularHairline, location: 0.0),
                            .init(color: ObsidianGlassPalette.hairlineMid, location: 0.30),
                            .init(color: ObsidianGlassPalette.hairlineSide, location: 0.72),
                            .init(color: ObsidianGlassPalette.hairlineBot, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.0
                )
        }
    }
}

/// Subtle 0.5pt machined vertical seam dividing segments inside `ObsidianHeaderConsole`.
public struct ObsidianHeaderDivider: View {
    public init() {}

    public var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.11))
            .frame(width: 0.5, height: 12)
    }
}

/// Interactive segment embedded flush inside `ObsidianHeaderConsole` (e.g. clickable mic grant or refresh icon).
public struct ObsidianHeaderActionSegment<LabelContent: View>: View {
    private let accentTint: Color?
    private let horizontalPadding: CGFloat
    private let helpText: String?
    private let action: () -> Void
    private let label: LabelContent

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(
        accentTint: Color? = nil,
        horizontalPadding: CGFloat = 9,
        helpText: String? = nil,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> LabelContent
    ) {
        self.accentTint = accentTint
        self.horizontalPadding = horizontalPadding
        self.helpText = helpText
        self.action = action
        self.label = label()
    }

    public var body: some View {
        let baseButton = Button(action: action) {
            label
                .padding(.horizontal, horizontalPadding)
                .frame(height: 22)
                .background(
                    Capsule(style: .continuous)
                        .fill(backgroundColor)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(borderColor, lineWidth: accentTint != nil || isHovered ? 0.65 : 0)
                )
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(
            ObsidianSquishButtonStyle(
                isDisabled: false,
                reduceMotion: reduceMotion,
                squishX: 1.02,
                squishY: 0.96
            )
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .padding(.horizontal, 2)

        if let helpText {
            baseButton.help(helpText)
        } else {
            baseButton
        }
    }

    private var backgroundColor: Color {
        if let accentTint {
            return accentTint.opacity(isHovered ? 0.22 : 0.14)
        }
        return isHovered ? Color.white.opacity(0.09) : Color.clear
    }

    private var borderColor: Color {
        if let accentTint {
            return accentTint.opacity(isHovered ? 0.48 : 0.28)
        }
        return isHovered ? Color.white.opacity(0.14) : Color.clear
    }
}
