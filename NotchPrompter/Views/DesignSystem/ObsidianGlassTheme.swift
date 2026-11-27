//
//  ObsidianGlassTheme.swift
//  NotchPrompter
//
//  Obsidian Hardware + Liquid-Glass color palette, CoreText slashed-zero typography,
//  studio stage backdrop, and reusable Satin Slate Cap surface primitives.
//

import SwiftUI
#if canImport(CoreText)
import CoreText
#endif

// MARK: - Unified Control Metrics

public enum ObsidianGlassMetrics {
    public static let dockButtonHeight: CGFloat = 34
    public static let dockButtonCornerRadius: CGFloat = 11
    public static let compactButtonHeight: CGFloat = 27
}

// MARK: - Obsidian Hardware Palette

public enum ObsidianGlassPalette {
    public static func srgbHex(_ hex: UInt32, opacity: Double = 1.0) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    public static let stageBase = srgbHex(0x040404)
    public static let stageSpotlight = srgbHex(0x101214)
    public static let housingTop = srgbHex(0x141718)
    public static let housingMid = srgbHex(0x1C1E20)
    public static let housingBottom = srgbHex(0x0D0D10)
    public static let recessedTop = srgbHex(0x08090B)
    public static let recessedBottom = srgbHex(0x0C0E11)
    public static let topSpecularHairline = srgbHex(0x3D3D3F)
    public static let innerBevel = srgbHex(0x2F2F31)
    public static let bottomLip = srgbHex(0x202226)
    public static let backlightLow = srgbHex(0x1C2126)
    public static let backlightHigh = srgbHex(0x404B5F)
    public static let emissiveSilver = srgbHex(0xC2CAD9)
    public static let emissiveIce = srgbHex(0xF7FEFF)
    public static let satinTop = srgbHex(0x656A6F)
    public static let satinMid = srgbHex(0x33363B)
    public static let satinBottom = srgbHex(0x3B4046)
    public static let tooltipFill = srgbHex(0x111314)
    public static let tooltipBorder = srgbHex(0x25282B)

    static let grooveDark = srgbHex(0x090A0C)
    static let hairlineMid = srgbHex(0x252729)
    static let hairlineSide = srgbHex(0x18191C)
    static let hairlineBot = srgbHex(0x121213)
    static let contactShadow = srgbHex(0x010101)
    static let backlitMid = srgbHex(0x283344)
    static let backlitTop = srgbHex(0x3F4E66)
    static let sapphireKiss = srgbHex(0x2568AB)
    static let amberKiss = srgbHex(0xC17E77)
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
                        .init(color: ObsidianGlassPalette.srgbHex(0x0A0C0E, opacity: 0.72), location: 0.45),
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

enum ObsidianCapTone: Equatable {
    case satinSlate
    case coolBacklit
    case destructive
}

/// Reusable Liquid-Glass Satin Slate Cap matching `LiquidGlassThumb.metal` highlights:
/// outer translucent crystal bevel with ±45° Fresnel corner catchlights + recessed groove + anodized slate plateau.
struct LiquidGlassCapBackground: View, Equatable {
    let cornerRadius: CGFloat
    let tone: ObsidianCapTone
    let isHovered: Bool
    let isDisabled: Bool
    let includeOuterShell: Bool
    let includeDropShadow: Bool

    init(
        cornerRadius: CGFloat,
        tone: ObsidianCapTone,
        isHovered: Bool,
        isDisabled: Bool,
        includeOuterShell: Bool = true,
        includeDropShadow: Bool = true
    ) {
        self.cornerRadius = cornerRadius
        self.tone = tone
        self.isHovered = isHovered
        self.isDisabled = isDisabled
        self.includeOuterShell = includeOuterShell
        self.includeDropShadow = includeDropShadow
    }

    nonisolated static func == (lhs: LiquidGlassCapBackground, rhs: LiquidGlassCapBackground) -> Bool {
        lhs.cornerRadius == rhs.cornerRadius
            && lhs.tone == rhs.tone
            && lhs.isHovered == rhs.isHovered
            && lhs.isDisabled == rhs.isDisabled
            && lhs.includeOuterShell == rhs.includeOuterShell
            && lhs.includeDropShadow == rhs.includeDropShadow
    }

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let grooveInset: CGFloat = 1.6
        let innerInset: CGFloat = 2.6
        let grooveRadius = max(2.0, cornerRadius - grooveInset)
        let innerRadius = max(2.0, cornerRadius - innerInset)
        let hoverBoost = (isHovered && !isDisabled) ? 0.14 : 0.0

        ZStack {
            if includeOuterShell {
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
            }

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

            // ±45° Diagonal Fresnel corner catchlights + hover Cauchy shimmer
            outerShape
                .strokeBorder(fresnelAngularGradient(hoverBoost: hoverBoost), lineWidth: 1.5)
        }
        .shadow(
            color: includeDropShadow
                ? ObsidianGlassPalette.contactShadow.opacity(isDisabled ? 0.28 : 0.54)
                : Color.clear,
            radius: includeDropShadow ? 4.0 : 0.0,
            x: 0,
            y: includeDropShadow ? 2.0 : 0.0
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

struct ObsidianSquishButtonStyle: ButtonStyle {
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
