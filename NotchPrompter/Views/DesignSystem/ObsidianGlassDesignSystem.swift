//
//  ObsidianGlassDesignSystem.swift
//  NotchPrompter
//
//  Shared Obsidian Hardware + Liquid-Glass Satin Slate Design System matching
//  LiquidGlassParameterSlider's optical materials, cool slate-blue backlight,
//  and slashed-zero monospace telemetry. Strictly event-driven (zero idle timers).
//

import SwiftUI
#if canImport(CoreText)
import CoreText
#endif

// MARK: - Obsidian Hardware Palette

public enum ObsidianGlassPalette {
    public static let stageBase = Color(.sRGB, red: 4.0 / 255.0, green: 4.0 / 255.0, blue: 4.0 / 255.0)               // #040404
    public static let stageSpotlight = Color(.sRGB, red: 16.0 / 255.0, green: 18.0 / 255.0, blue: 20.0 / 255.0)     // #101214
    public static let housingTop = Color(.sRGB, red: 20.0 / 255.0, green: 23.0 / 255.0, blue: 24.0 / 255.0)         // #141718
    public static let housingMid = Color(.sRGB, red: 28.0 / 255.0, green: 30.0 / 255.0, blue: 32.0 / 255.0)         // #1C1E20
    public static let housingBottom = Color(.sRGB, red: 13.0 / 255.0, green: 13.0 / 255.0, blue: 16.0 / 255.0)      // #0D0D10
    public static let recessedTop = Color(.sRGB, red: 8.0 / 255.0, green: 9.0 / 255.0, blue: 11.0 / 255.0)          // #08090B
    public static let recessedBottom = Color(.sRGB, red: 12.0 / 255.0, green: 14.0 / 255.0, blue: 17.0 / 255.0)     // #0C0E11
    public static let topSpecularHairline = Color(.sRGB, red: 61.0 / 255.0, green: 61.0 / 255.0, blue: 63.0 / 255.0)// #3D3D3F
    public static let innerBevel = Color(.sRGB, red: 47.0 / 255.0, green: 47.0 / 255.0, blue: 49.0 / 255.0)         // #2F2F31
    public static let bottomLip = Color(.sRGB, red: 32.0 / 255.0, green: 34.0 / 255.0, blue: 38.0 / 255.0)          // #202226
    public static let backlightLow = Color(.sRGB, red: 28.0 / 255.0, green: 33.0 / 255.0, blue: 38.0 / 255.0)       // #1C2126
    public static let backlightHigh = Color(.sRGB, red: 64.0 / 255.0, green: 75.0 / 255.0, blue: 95.0 / 255.0)      // #404B5F
    public static let emissiveSilver = Color(.sRGB, red: 194.0 / 255.0, green: 202.0 / 255.0, blue: 217.0 / 255.0)  // #C2CAD9
    public static let emissiveIce = Color(.sRGB, red: 247.0 / 255.0, green: 254.0 / 255.0, blue: 255.0 / 255.0)     // #F7FEFF
    public static let satinTop = Color(.sRGB, red: 101.0 / 255.0, green: 106.0 / 255.0, blue: 111.0 / 255.0)        // #656A6F
    public static let satinMid = Color(.sRGB, red: 51.0 / 255.0, green: 54.0 / 255.0, blue: 59.0 / 255.0)           // #33363B
    public static let satinBottom = Color(.sRGB, red: 59.0 / 255.0, green: 64.0 / 255.0, blue: 70.0 / 255.0)         // #3B4046
    public static let tooltipFill = Color(.sRGB, red: 17.0 / 255.0, green: 19.0 / 255.0, blue: 20.0 / 255.0)         // #111314
    public static let tooltipBorder = Color(.sRGB, red: 37.0 / 255.0, green: 40.0 / 255.0, blue: 43.0 / 255.0)       // #25282B

    fileprivate static let grooveDark = Color(.sRGB, red: 9.0 / 255.0, green: 10.0 / 255.0, blue: 12.0 / 255.0)     // #090A0C
    fileprivate static let hairlineMid = Color(.sRGB, red: 37.0 / 255.0, green: 39.0 / 255.0, blue: 41.0 / 255.0)   // #252729
    fileprivate static let hairlineSide = Color(.sRGB, red: 24.0 / 255.0, green: 25.0 / 255.0, blue: 28.0 / 255.0)  // #18191C
    fileprivate static let hairlineBot = Color(.sRGB, red: 18.0 / 255.0, green: 18.0 / 255.0, blue: 19.0 / 255.0)   // #121213
    fileprivate static let contactShadow = Color(.sRGB, red: 1.0 / 255.0, green: 1.0 / 255.0, blue: 1.0 / 255.0)    // #010101
    fileprivate static let backlitMid = Color(.sRGB, red: 40.0 / 255.0, green: 51.0 / 255.0, blue: 68.0 / 255.0)    // #283344
    fileprivate static let backlitTop = Color(.sRGB, red: 63.0 / 255.0, green: 78.0 / 255.0, blue: 102.0 / 255.0)   // #3F4E66
    fileprivate static let sapphireKiss = Color(.sRGB, red: 37.0 / 255.0, green: 104.0 / 255.0, blue: 171.0 / 255.0)// #2568AB
    fileprivate static let amberKiss = Color(.sRGB, red: 193.0 / 255.0, green: 126.0 / 255.0, blue: 119.0 / 255.0)  // #C17E77
}

// MARK: - Slashed-Zero Tabular Monospace Typography

public enum ObsidianGlassFont {
    public static func slashedZeroMono(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        #if canImport(CoreText)
        let baseFont = CTFontCreateUIFontForLanguage(.userFixedPitch, size, nil)
            ?? CTFontCreateWithName("SFMono-Medium" as CFString, size, nil)
        let baseDesc = CTFontCopyFontDescriptor(baseFont)
        let featureDict: [CFString: Any] = [
            kCTFontFeatureTypeIdentifierKey: kTypographicExtrasType,
            kCTFontFeatureSelectorIdentifierKey: kSlashedZeroOnSelector
        ]
        let traitsDict: [CFString: Any] = [
            kCTFontWeightTrait: coreTextWeight(for: weight)
        ]
        let attrs: [CFString: Any] = [
            kCTFontFeatureSettingsAttribute: [featureDict],
            kCTFontTraitsAttribute: traitsDict
        ]
        let slashedDesc = CTFontDescriptorCreateCopyWithAttributes(baseDesc, attrs as CFDictionary)
        let ctFont = CTFontCreateWithFontDescriptor(slashedDesc, size, nil)
        return Font(ctFont)
        #else
        return .system(size: size, weight: weight, design: .monospaced)
        #endif
    }

    private static func coreTextWeight(for weight: Font.Weight) -> Double {
        switch weight {
        case .ultraLight: return -0.80
        case .thin: return -0.60
        case .light: return -0.40
        case .regular: return 0.00
        case .medium: return 0.23
        case .semibold: return 0.30
        case .bold: return 0.40
        case .heavy: return 0.56
        case .black: return 0.62
        default: return 0.23
        }
    }
}

// MARK: - Stage Backdrop

public struct ObsidianStageBackdrop: View, Equatable {
    public init() {}

    public nonisolated static func == (lhs: ObsidianStageBackdrop, rhs: ObsidianStageBackdrop) -> Bool {
        true
    }

    public var body: some View {
        GeometryReader { proxy in
            let w = max(320.0, proxy.size.width)
            let h = max(240.0, proxy.size.height)
            ZStack {
                ObsidianGlassPalette.stageBase

                RadialGradient(
                    stops: [
                        .init(color: ObsidianGlassPalette.stageSpotlight, location: 0.0),
                        .init(color: Color(.sRGB, red: 10.0 / 255.0, green: 12.0 / 255.0, blue: 14.0 / 255.0, opacity: 0.72), location: 0.45),
                        .init(color: ObsidianGlassPalette.stageBase.opacity(0.0), location: 1.0)
                    ],
                    center: UnitPoint(x: 0.5, y: 0.04),
                    startRadius: 24.0,
                    endRadius: max(w, h) * 0.72
                )
            }
            .drawingGroup(opaque: true)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Shared Hardware Surface Primitives

private enum ObsidianCapTone: Equatable {
    case satinSlate
    case coolBacklit
    case destructive
}

/// Reusable Liquid-Glass Satin Slate Cap matching `LiquidGlassThumb.metal` highlights:
/// outer translucent crystal bevel with ±45° Fresnel corner catchlights + recessed groove + anodized slate plateau.
private struct LiquidGlassCapBackground: View, Equatable {
    let cornerRadius: CGFloat
    let tone: ObsidianCapTone
    let isHovered: Bool
    let isDisabled: Bool

    nonisolated static func == (lhs: LiquidGlassCapBackground, rhs: LiquidGlassCapBackground) -> Bool {
        lhs.cornerRadius == rhs.cornerRadius
            && lhs.tone == rhs.tone
            && lhs.isHovered == rhs.isHovered
            && lhs.isDisabled == rhs.isDisabled
    }

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let grooveInset: CGFloat = 1.6
        let innerInset: CGFloat = 2.6
        let grooveRadius = max(2.0, cornerRadius - grooveInset)
        let innerRadius = max(2.0, cornerRadius - innerInset)
        let hoverBoost = (isHovered && !isDisabled) ? 0.14 : 0.0

        ZStack {
            // Outer crystal shell + unified Fresnel corner catchlights
            outerShape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(.sRGB, red: 0.53, green: 0.58, blue: 0.64, opacity: isDisabled ? 0.16 : 0.34 + hoverBoost), location: 0.0),
                            .init(color: Color(.sRGB, red: 0.14, green: 0.16, blue: 0.19, opacity: 0.90), location: 0.48),
                            .init(color: Color(.sRGB, red: 0.43, green: 0.47, blue: 0.54, opacity: isDisabled ? 0.14 : 0.30 + hoverBoost), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    outerShape
                        .strokeBorder(fresnelAngularGradient(hoverBoost: hoverBoost), lineWidth: 1.5)
                )

            // Thin dark recessed groove
            RoundedRectangle(cornerRadius: grooveRadius, style: .continuous)
                .fill(ObsidianGlassPalette.grooveDark)
                .padding(grooveInset)

            // Anodized satin plateau
            RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                .fill(plateauFill)
                .overlay(
                    RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                        .strokeBorder(plateauRimGradient, lineWidth: 0.8)
                )
                .padding(innerInset)
        }
        .shadow(
            color: ObsidianGlassPalette.contactShadow.opacity(isDisabled ? 0.28 : 0.54),
            radius: 4.0,
            x: 0,
            y: 2.0
        )
    }

    private func fresnelAngularGradient(hoverBoost: Double) -> AngularGradient {
        let rimBlue = ObsidianGlassPalette.sapphireKiss.opacity(isDisabled ? 0.25 : 0.56 + hoverBoost)
        let rimAmber = ObsidianGlassPalette.amberKiss.opacity(isDisabled ? 0.20 : 0.46 + hoverBoost)
        let crispCorner = Color.white.opacity(isDisabled ? 0.32 : (0.90 + min(0.10, hoverBoost)))
        let mutedCorner = Color.white.opacity(isDisabled ? 0.20 : (0.60 + hoverBoost))
        let trough = Color(.sRGB, red: 0.24, green: 0.27, blue: 0.31, opacity: 0.85)

        return AngularGradient(
            stops: [
                .init(color: trough, location: 0.00),
                .init(color: crispCorner, location: 0.125),  // +45° bottom-right
                .init(color: rimBlue, location: 0.25),
                .init(color: mutedCorner, location: 0.375),  // +135° bottom-left
                .init(color: rimAmber, location: 0.50),
                .init(color: crispCorner, location: 0.625),  // +225° top-left
                .init(color: rimBlue, location: 0.75),
                .init(color: mutedCorner, location: 0.875),  // +315° top-right
                .init(color: trough, location: 1.00)
            ],
            center: .center
        )
    }

    private var plateauFill: LinearGradient {
        switch tone {
        case .satinSlate:
            return LinearGradient(
                stops: [
                    .init(color: isHovered && !isDisabled ? Color(.sRGB, red: 0.44, green: 0.47, blue: 0.51) : ObsidianGlassPalette.satinTop, location: 0.0),
                    .init(color: ObsidianGlassPalette.satinMid, location: 0.54),
                    .init(color: ObsidianGlassPalette.satinBottom, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

        case .coolBacklit:
            return LinearGradient(
                stops: [
                    .init(color: isHovered && !isDisabled ? Color(.sRGB, red: 0.30, green: 0.37, blue: 0.48) : ObsidianGlassPalette.backlitTop, location: 0.0),
                    .init(color: ObsidianGlassPalette.backlitMid, location: 0.52),
                    .init(color: ObsidianGlassPalette.backlightLow, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

        case .destructive:
            return LinearGradient(
                stops: [
                    .init(color: Color(.sRGB, red: 0.31, green: 0.15, blue: 0.18), location: 0.0),
                    .init(color: Color(.sRGB, red: 0.18, green: 0.09, blue: 0.11), location: 0.58),
                    .init(color: Color(.sRGB, red: 0.21, green: 0.11, blue: 0.13), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var plateauRimGradient: LinearGradient {
        let topTint: Color
        switch tone {
        case .satinSlate:
            topTint = Color.white.opacity(isDisabled ? 0.08 : 0.20)
        case .coolBacklit:
            topTint = ObsidianGlassPalette.emissiveSilver.opacity(isDisabled ? 0.14 : 0.42)
        case .destructive:
            topTint = Color(.sRGB, red: 0.97, green: 0.44, blue: 0.44, opacity: isDisabled ? 0.15 : 0.42)
        }
        return LinearGradient(
            stops: [
                .init(color: topTint, location: 0.0),
                .init(color: Color.clear, location: 0.45),
                .init(color: Color.white.opacity(0.05), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private struct ObsidianSquishButtonStyle: ButtonStyle {
    let isDisabled: Bool
    let reduceMotion: Bool
    let squishX: CGFloat
    let squishY: CGFloat

    init(
        isDisabled: Bool,
        reduceMotion: Bool,
        squishX: CGFloat = 1.028,
        squishY: CGFloat = 0.968
    ) {
        self.isDisabled = isDisabled
        self.reduceMotion = reduceMotion
        self.squishX = squishX
        self.squishY = squishY
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && !isDisabled && !reduceMotion
        configuration.label
            .scaleEffect(x: pressed ? squishX : 1.0, y: pressed ? squishY : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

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
                            .init(color: Color(.sRGB, red: 26.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0, opacity: 0.18), location: 0.24),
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

// MARK: - Liquid-Glass Segmented Control

public struct ObsidianGlassSegmentedControl<SelectionValue: Hashable & Identifiable>: View {
    @Binding private var selection: SelectionValue
    private let options: [SelectionValue]
    private let titleForOption: (SelectionValue) -> String

    @Namespace private var glassThumbNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredID: SelectionValue.ID?

    public init(
        selection: Binding<SelectionValue>,
        options: [SelectionValue],
        titleForOption: @escaping (SelectionValue) -> String
    ) {
        self._selection = selection
        self.options = options
        self.titleForOption = titleForOption
    }

    public var body: some View {
        let trackShape = Capsule(style: .continuous)

        HStack(spacing: 3) {
            ForEach(options) { option in
                let isSelected = (option == selection)
                let isHovered = (hoveredID == option.id)

                Button {
                    guard option != selection else { return }
                    if reduceMotion {
                        selection = option
                    } else {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                            selection = option
                        }
                    }
                } label: {
                    Text(titleForOption(option))
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(
                            isSelected
                                ? ObsidianGlassPalette.emissiveIce
                                : ObsidianGlassPalette.emissiveSilver.opacity(isHovered ? 0.90 : 0.62)
                        )
                        .lineLimit(1)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background {
                            if isSelected {
                                LiquidGlassCapBackground(
                                    cornerRadius: 12,
                                    tone: .satinSlate,
                                    isHovered: isHovered,
                                    isDisabled: false
                                )
                                .equatable()
                                .matchedGeometryEffect(id: "obsidianSegmentThumb", in: glassThumbNamespace)
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(ObsidianSquishButtonStyle(isDisabled: false, reduceMotion: reduceMotion, squishX: 1.022, squishY: 0.975))
                .onHover { hovering in
                    hoveredID = hovering ? option.id : (hoveredID == option.id ? nil : hoveredID)
                }
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background {
            ZStack {
                trackShape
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

                trackShape
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: ObsidianGlassPalette.topSpecularHairline.opacity(0.65), location: 0.0),
                                .init(color: ObsidianGlassPalette.hairlineSide, location: 0.65),
                                .init(color: ObsidianGlassPalette.bottomLip.opacity(0.75), location: 1.0)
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

// MARK: - Obsidian Liquid-Glass Button

public enum ObsidianGlassButtonRole: Sendable {
    case standard
    case secondary
    case destructive
}

public struct ObsidianGlassButton: View {
    private let title: String
    private let systemImage: String?
    private let role: ObsidianGlassButtonRole
    private let isCompact: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(
        _ title: String,
        systemImage: String? = nil,
        role: ObsidianGlassButtonRole = .standard,
        isCompact: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.role = role
        self.isCompact = isCompact
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        let radius: CGFloat = isCompact ? 9.5 : 11.5

        Button(action: action) {
            HStack(spacing: isCompact ? 5 : 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: isCompact ? 11.0 : 12.0, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: isCompact ? 11.5 : 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, isCompact ? 11 : 14)
            .padding(.vertical, isCompact ? 5.5 : 7.5)
            .background {
                buttonBackground(cornerRadius: radius)
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(ObsidianSquishButtonStyle(isDisabled: isDisabled, reduceMotion: reduceMotion))
        .disabled(isDisabled)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var foregroundColor: Color {
        let base: Color
        switch role {
        case .standard:
            base = ObsidianGlassPalette.emissiveIce
        case .secondary:
            base = ObsidianGlassPalette.emissiveSilver
        case .destructive:
            base = Color(.sRGB, red: 0.99, green: 0.81, blue: 0.81)
        }
        return base.opacity(isDisabled ? 0.42 : 1.0)
    }

    @ViewBuilder
    private func buttonBackground(cornerRadius: CGFloat) -> some View {
        switch role {
        case .standard:
            LiquidGlassCapBackground(
                cornerRadius: cornerRadius,
                tone: .satinSlate,
                isHovered: isHovered,
                isDisabled: isDisabled
            )
            .equatable()

        case .destructive:
            LiquidGlassCapBackground(
                cornerRadius: cornerRadius,
                tone: .destructive,
                isHovered: isHovered,
                isDisabled: isDisabled
            )
            .equatable()

        case .secondary:
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            ZStack {
                shape
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: isHovered && !isDisabled ? ObsidianGlassPalette.housingMid : ObsidianGlassPalette.housingTop, location: 0.0),
                                .init(color: ObsidianGlassPalette.housingBottom, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(
                        color: ObsidianGlassPalette.contactShadow.opacity(isDisabled ? 0.25 : 0.45),
                        radius: 4.0,
                        x: 0.0,
                        y: 2.0
                    )

                shape
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: ObsidianGlassPalette.topSpecularHairline.opacity(isDisabled ? 0.35 : (isHovered ? 1.0 : 0.85)), location: 0.0),
                                .init(color: ObsidianGlassPalette.hairlineSide, location: 0.65),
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
}

// MARK: - Liquid-Glass Toggle Pill

public struct ObsidianGlassTogglePill: View {
    private let title: String
    @Binding private var isOn: Bool
    private let showCheckmark: Bool
    private let compactWidth: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(
        title: String,
        isOn: Binding<Bool>,
        showCheckmark: Bool = true,
        compactWidth: CGFloat? = nil
    ) {
        self.title = title
        self._isOn = isOn
        self.showCheckmark = showCheckmark
        self.compactWidth = compactWidth
    }

    public var body: some View {
        let shape = Capsule(style: .continuous)

        Button {
            if reduceMotion {
                isOn.toggle()
            } else {
                withAnimation(.easeOut(duration: 0.16)) {
                    isOn.toggle()
                }
            }
        } label: {
            HStack(spacing: 5) {
                if showCheckmark {
                    Image(systemName: isOn ? "checkmark" : "circle")
                        .font(.system(size: isOn ? 9.5 : 8.5, weight: .bold))
                        .foregroundStyle(
                            isOn
                                ? ObsidianGlassPalette.emissiveIce
                                : ObsidianGlassPalette.emissiveSilver.opacity(0.45)
                        )
                }

                Text(title)
                    .font(.system(size: 11.5, weight: isOn ? .semibold : .medium))
                    .foregroundStyle(
                        isOn
                            ? ObsidianGlassPalette.emissiveIce
                            : ObsidianGlassPalette.emissiveSilver.opacity(isHovered ? 0.86 : 0.62)
                    )
                    .lineLimit(1)
            }
            .padding(.horizontal, compactWidth == nil ? 11 : 6)
            .padding(.vertical, 4.5)
            .frame(width: compactWidth)
            .background {
                if isOn {
                    LiquidGlassCapBackground(
                        cornerRadius: 12,
                        tone: .coolBacklit,
                        isHovered: isHovered,
                        isDisabled: false
                    )
                    .equatable()
                    .shadow(color: ObsidianGlassPalette.backlightHigh.opacity(0.32), radius: 3.5, x: 0, y: 0)
                } else {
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
                        shape
                            .strokeBorder(
                                ObsidianGlassPalette.topSpecularHairline.opacity(isHovered ? 0.80 : 0.45),
                                lineWidth: 0.9
                            )
                    }
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(ObsidianSquishButtonStyle(isDisabled: false, reduceMotion: reduceMotion))
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

// MARK: - Obsidian Status & Telemetry Pill

public struct ObsidianGlassStatusPill: View {
    private let dotColor: Color?
    private let systemImage: String?
    private let text: String
    private let tintColor: Color?
    private let isMonospaced: Bool
    private let action: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(
        dotColor: Color? = nil,
        systemImage: String? = nil,
        text: String,
        tintColor: Color? = nil,
        isMonospaced: Bool = false,
        action: (() -> Void)? = nil
    ) {
        self.dotColor = dotColor
        self.systemImage = systemImage
        self.text = text
        self.tintColor = tintColor
        self.isMonospaced = isMonospaced
        self.action = action
    }

    public var body: some View {
        if let action {
            Button(action: action) {
                pillContent
            }
            .buttonStyle(ObsidianSquishButtonStyle(isDisabled: false, reduceMotion: reduceMotion, squishX: 1.022, squishY: 0.975))
            .onHover { hovering in
                isHovered = hovering
            }
        } else {
            pillContent
        }
    }

    private var pillContent: some View {
        let shape = Capsule(style: .continuous)
        let resolvedTextColor = tintColor ?? (isMonospaced ? ObsidianGlassPalette.emissiveIce : ObsidianGlassPalette.emissiveSilver)

        return HStack(spacing: 5.5) {
            if let dotColor {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6.0, height: 6.0)
                    .shadow(color: dotColor.opacity(0.65), radius: 3.0)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(resolvedTextColor)
            }

            Text(text)
                .font(
                    isMonospaced
                        ? ObsidianGlassFont.slashedZeroMono(size: 11.0, weight: .semibold)
                        : .system(size: 11.0, weight: .medium)
                )
                .monospacedDigit()
                .foregroundStyle(resolvedTextColor)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4.5)
        .background {
            ZStack {
                shape
                    .fill(ObsidianGlassPalette.tooltipFill)
                    .shadow(color: ObsidianGlassPalette.contactShadow.opacity(0.45), radius: 3.5, x: 0, y: 1.5)

                shape
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: ObsidianGlassPalette.topSpecularHairline.opacity(isHovered ? 0.95 : 0.72), location: 0.0),
                                .init(color: ObsidianGlassPalette.tooltipBorder, location: 0.55),
                                .init(color: ObsidianGlassPalette.hairlineBot, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
            }
        }
        .contentShape(shape)
    }
}

// MARK: - Obsidian Liquid-Glass Squircle Icon Button

public struct ObsidianGlassIconButton: View {
    private let systemName: String
    private let helpText: String
    private let size: CGFloat
    private let isAccent: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(
        systemName: String,
        helpText: String,
        size: CGFloat = 26,
        isAccent: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.helpText = helpText
        self.size = size
        self.isAccent = isAccent
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        let radius = size * 0.40
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: max(10.5, size * 0.43), weight: .semibold))
                .foregroundStyle(
                    ObsidianGlassPalette.emissiveIce.opacity(isDisabled ? 0.36 : 0.96)
                )
                .frame(width: size, height: size)
                .background {
                    if isAccent || isHovered {
                        LiquidGlassCapBackground(
                            cornerRadius: radius,
                            tone: isAccent ? .coolBacklit : .satinSlate,
                            isHovered: isHovered,
                            isDisabled: isDisabled
                        )
                        .equatable()
                    } else {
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
                            shape
                                .strokeBorder(
                                    LinearGradient(
                                        stops: [
                                            .init(color: ObsidianGlassPalette.topSpecularHairline.opacity(isDisabled ? 0.35 : 0.85), location: 0.0),
                                            .init(color: ObsidianGlassPalette.hairlineSide, location: 0.65),
                                            .init(color: ObsidianGlassPalette.hairlineBot, location: 1.0)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.95
                                )
                        }
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(ObsidianSquishButtonStyle(isDisabled: isDisabled, reduceMotion: reduceMotion, squishX: 1.06, squishY: 0.94))
        .disabled(isDisabled)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

// MARK: - Obsidian Menu Chrome

public struct ObsidianGlassMenuChrome<LabelContent: View>: View {
    private let isCompact: Bool
    private let label: LabelContent

    @State private var isHovered = false

    public init(isCompact: Bool = true, @ViewBuilder label: () -> LabelContent) {
        self.isCompact = isCompact
        self.label = label()
    }

    public var body: some View {
        let radius: CGFloat = isCompact ? 9.5 : 11.0
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        label
            .foregroundStyle(ObsidianGlassPalette.emissiveSilver)
            .padding(.horizontal, isCompact ? 11 : 13)
            .padding(.vertical, isCompact ? 5.5 : 7.0)
            .background {
                ZStack {
                    shape
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: isHovered ? ObsidianGlassPalette.housingMid : ObsidianGlassPalette.housingTop, location: 0.0),
                                    .init(color: ObsidianGlassPalette.housingBottom, location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: ObsidianGlassPalette.contactShadow.opacity(0.42), radius: 4.0, x: 0.0, y: 2.0)

                    shape
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: ObsidianGlassPalette.topSpecularHairline.opacity(isHovered ? 1.0 : 0.85), location: 0.0),
                                    .init(color: ObsidianGlassPalette.hairlineSide, location: 0.65),
                                    .init(color: ObsidianGlassPalette.hairlineBot, location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.0
                        )
                }
            }
            .contentShape(shape)
            .onHover { hovering in
                isHovered = hovering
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
