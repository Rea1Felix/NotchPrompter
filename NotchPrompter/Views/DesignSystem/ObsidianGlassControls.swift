//
//  ObsidianGlassControls.swift
//  NotchPrompter
//
//  Interactive Obsidian Hardware + Liquid-Glass controls: segmented control,
//  action buttons, toggle pills, icon buttons, and custom menu chrome.
//

import SwiftUI

// MARK: - Liquid-Glass Segmented Control

public struct ObsidianGlassSegmentedControl<SelectionValue: Hashable & Identifiable>: View {
    @Binding private var selection: SelectionValue
    private let options: [SelectionValue]
    private let isCompact: Bool
    private let isOptionDisabled: ((SelectionValue) -> Bool)?
    private let helpForOption: ((SelectionValue) -> String?)?
    private let titleForOption: (SelectionValue) -> String

    @Namespace private var glassThumbNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredID: SelectionValue.ID?

    public init(
        selection: Binding<SelectionValue>,
        options: [SelectionValue],
        isCompact: Bool = false,
        isOptionDisabled: ((SelectionValue) -> Bool)? = nil,
        helpForOption: ((SelectionValue) -> String?)? = nil,
        titleForOption: @escaping (SelectionValue) -> String
    ) {
        self._selection = selection
        self.options = options
        self.isCompact = isCompact
        self.isOptionDisabled = isOptionDisabled
        self.helpForOption = helpForOption
        self.titleForOption = titleForOption
    }

    public var body: some View {
        let trackShape = Capsule(style: .continuous)

        HStack(spacing: isCompact ? 2 : 3) {
            ForEach(options) { option in
                let isSelected = (option == selection)
                let disabled = isOptionDisabled?(option) ?? false
                let isHovered = !disabled && (hoveredID == option.id)

                let segmentButton = Button {
                    guard !disabled, option != selection else { return }
                    if reduceMotion {
                        selection = option
                    } else {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                            selection = option
                        }
                    }
                } label: {
                    Text(titleForOption(option))
                        .font(.system(size: isCompact ? 11.0 : 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(
                            disabled
                                ? ObsidianGlassPalette.emissiveSilver.opacity(0.28)
                                : (isSelected
                                    ? ObsidianGlassPalette.emissiveIce
                                    : ObsidianGlassPalette.emissiveSilver.opacity(isHovered ? 0.90 : 0.62))
                        )
                        .lineLimit(1)
                        .padding(.horizontal, isCompact ? 9 : 11)
                        .padding(.vertical, isCompact ? 3.5 : 5)
                        .background {
                            if isSelected {
                                LiquidGlassCapBackground(
                                    cornerRadius: isCompact ? 10 : 12,
                                    tone: .satinSlate,
                                    isHovered: isHovered,
                                    isDisabled: disabled
                                )
                                .equatable()
                                .matchedGeometryEffect(id: "obsidianSegmentThumb", in: glassThumbNamespace)
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(ObsidianSquishButtonStyle(isDisabled: disabled, reduceMotion: reduceMotion, squishX: 1.022, squishY: 0.975))
                .disabled(disabled)
                .onHover { hovering in
                    hoveredID = (hovering && !disabled) ? option.id : (hoveredID == option.id ? nil : hoveredID)
                }
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])

                if let help = helpForOption?(option), !help.isEmpty {
                    segmentButton.help(help)
                } else {
                    segmentButton
                }
            }
        }
        .padding(isCompact ? 2.5 : 3)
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
        let radius: CGFloat = isCompact ? 9.5 : ObsidianGlassMetrics.dockButtonCornerRadius
        let buttonHeight: CGFloat = isCompact ? ObsidianGlassMetrics.compactButtonHeight : ObsidianGlassMetrics.dockButtonHeight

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
            .frame(height: buttonHeight)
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

// MARK: - Machined Obsidian Hardware Switch

public struct ObsidianGlassSwitch: View {
    @Binding private var isOn: Bool
    private let isDisabled: Bool
    private let onLabel: String?
    private let offLabel: String?
    private let accessibilityLabelText: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(
        isOn: Binding<Bool>,
        isDisabled: Bool = false,
        onLabel: String? = nil,
        offLabel: String? = nil,
        accessibilityLabel: String? = nil
    ) {
        self._isOn = isOn
        self.isDisabled = isDisabled
        self.onLabel = onLabel
        self.offLabel = offLabel
        self.accessibilityLabelText = accessibilityLabel
    }

    public var body: some View {
        let hasLabels = onLabel != nil || offLabel != nil
        let trackWidth: CGFloat = hasLabels ? 50 : 40
        let thumbOffset: CGFloat = hasLabels ? (isOn ? 14 : -14) : (isOn ? 9 : -9)
        let trackShape = Capsule(style: .continuous)
        let toggleAction = Button {
            guard !isDisabled else { return }
            if reduceMotion {
                isOn.toggle()
            } else {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                    isOn.toggle()
                }
            }
        } label: {
            ZStack {
                trackShape
                    .fill(
                        isOn
                            ? LinearGradient(
                                stops: [
                                    .init(color: ObsidianGlassPalette.backlightLow, location: 0.0),
                                    .init(color: ObsidianGlassPalette.backlitMid, location: 0.55),
                                    .init(color: ObsidianGlassPalette.backlitTop, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            : LinearGradient(
                                stops: [
                                    .init(color: ObsidianGlassPalette.recessedTop, location: 0.0),
                                    .init(color: ObsidianGlassPalette.recessedBottom, location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
                    .overlay(
                        trackShape
                            .strokeBorder(
                                isOn
                                    ? ObsidianGlassPalette.emissiveSilver.opacity(isDisabled ? 0.20 : 0.44)
                                    : ObsidianGlassPalette.topSpecularHairline.opacity(isHovered && !isDisabled ? 0.72 : 0.45),
                                lineWidth: 0.9
                            )
                    )

                if hasLabels {
                    HStack(spacing: 0) {
                        Text(onLabel ?? "")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(isDisabled ? 0.45 : 0.96))
                            .opacity(isOn ? 1 : 0)
                            .padding(.leading, 6)
                        Spacer(minLength: 0)
                        Text(offLabel ?? "")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(isDisabled ? 0.35 : 0.68))
                            .opacity(isOn ? 0 : 1)
                            .padding(.trailing, 6)
                    }
                    .lineLimit(1)
                }

                LiquidGlassCapBackground(
                    cornerRadius: 9,
                    tone: isOn ? .coolBacklit : .satinSlate,
                    isHovered: isHovered,
                    isDisabled: isDisabled
                )
                .equatable()
                .frame(width: 18, height: 18)
                .offset(x: thumbOffset)
            }
            .frame(width: trackWidth, height: 22)
            .contentShape(trackShape)
        }
        .buttonStyle(ObsidianSquishButtonStyle(isDisabled: isDisabled, reduceMotion: reduceMotion, squishX: 1.04, squishY: 0.94))
        .disabled(isDisabled)
        .onHover { hovering in
            isHovered = hovering
        }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(isOn ? (onLabel ?? "開啟") : (offLabel ?? "關閉"))
        .accessibilityAddTraits(.isButton)

        if let accessibilityLabelText, !accessibilityLabelText.isEmpty {
            toggleAction.accessibilityLabel(accessibilityLabelText)
        } else {
            toggleAction
        }
    }
}
