import CoreGraphics
import NotchPrompterCore
import SwiftUI

private enum DisplaySwitchOption: Hashable, Identifiable {
    case automatic
    case externalPlaceholder
    case screen(CGDirectDisplayID, label: String, fullName: String)

    var id: String {
        switch self {
        case .automatic:
            return "auto"
        case .externalPlaceholder:
            return "external-placeholder"
        case .screen(let displayID, _, _):
            return "screen-\(displayID)"
        }
    }

    var title: String {
        switch self {
        case .automatic:
            return "自動瀏海"
        case .externalPlaceholder:
            return "外接螢幕"
        case .screen(_, let label, _):
            return label
        }
    }

    var tooltip: String? {
        switch self {
        case .automatic:
            return "自動貼合內建螢幕瀏海"
        case .externalPlaceholder:
            return "連接外接螢幕後即可一鍵切換"
        case .screen(_, _, let fullName):
            return fullName
        }
    }
}

/// Right WYSIWYG notch preview and Liquid-Glass hardware parameter rack.
struct AppearanceControlPane: View {
    @Bindable var coordinator: TeleprompterCoordinator

    private let obsidianAmber = Color(red: 0.99, green: 0.72, blue: 0.36)
    private let obsidianRed = Color(red: 0.98, green: 0.40, blue: 0.42)

    var body: some View {
        VStack(spacing: 10) {
            previewCardSection
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            appearanceAndHotKeyCard
        }
    }

    private var previewCardSection: some View {
        LiveNotchPreviewCard(
            appearance: coordinator.appearance,
            readingContext: coordinator.readingContext,
            hotKeyLabel: coordinator.hotKeyPreset.displayTitle,
            hasNotch: coordinator.selectedScreenHasNotch,
            isVoiceFollowing: coordinator.isVoiceFollowing,
            isPaused: coordinator.isPaused,
            liveOverlayHeight: coordinator.isOverlayVisible ? coordinator.currentOverlayHeight : nil
        )
    }

    private var displaySwitchOptions: [DisplaySwitchOption] {
        let externalScreens = coordinator.availableScreens.filter { !$0.isBuiltIn }
        if externalScreens.isEmpty {
            return [.automatic, .externalPlaceholder]
        }
        if externalScreens.count == 1, let single = externalScreens.first {
            return [
                .automatic,
                .screen(single.id, label: "外接螢幕", fullName: single.localizedName)
            ]
        }
        return [.automatic] + externalScreens.enumerated().map { idx, screen in
            .screen(screen.id, label: "外接 \(idx + 1)", fullName: screen.localizedName)
        }
    }

    private var appearanceAndHotKeyCard: some View {
        let fontSizeBinding = Binding<Double>(
            get: { Double(coordinator.appearance.fontSize) },
            set: { coordinator.appearance.fontSize = CGFloat($0.rounded()) }
        )
        let primaryColumnWidthBinding = Binding<Double>(
            get: { Double(coordinator.appearance.primaryColumnWidth) },
            set: { coordinator.appearance.primaryColumnWidth = CGFloat(($0 / 10.0).rounded() * 10.0) }
        )
        let panelWidthBinding = Binding<Double>(
            get: { Double(coordinator.appearance.panelWidth) },
            set: { coordinator.appearance.panelWidth = CGFloat(($0 / 10.0).rounded() * 10.0) }
        )
        let panelHeightBinding = Binding<Double>(
            get: { Double(coordinator.appearance.panelHeight) },
            set: { coordinator.appearance.panelHeight = CGFloat(($0 / 4.0).rounded() * 4.0) }
        )
        let autoHeightBinding = Binding<Bool>(
            get: { coordinator.appearance.overflowMode == .autoExpandHeight },
            set: { coordinator.appearance.overflowMode = $0 ? .autoExpandHeight : .autoFitText }
        )
        let opacityBinding = Binding<Double>(
            get: { coordinator.appearance.backgroundOpacity * 100.0 },
            set: { coordinator.appearance.backgroundOpacity = ($0 / 5.0).rounded() * 0.05 }
        )
        let glowBinding = Binding<Double>(
            get: { coordinator.appearance.glow.effectiveMultiplier * 100.0 },
            set: { coordinator.appearance.glow.setLevel($0 / 100.0) }
        )
        let glowEnabledBinding = Binding<Bool>(
            get: { coordinator.appearance.glow.isEnabled },
            set: { coordinator.appearance.glow.setEnabled($0) }
        )

        let options = displaySwitchOptions
        let displaySelection = Binding<DisplaySwitchOption>(
            get: {
                if let selectedID = coordinator.selectedScreenID,
                   let matched = options.first(where: {
                       if case .screen(let id, _, _) = $0 { return id == selectedID }
                       return false
                   }) {
                    return matched
                }
                return .automatic
            },
            set: { newValue in
                switch newValue {
                case .automatic:
                    coordinator.selectedScreenID = nil
                case .externalPlaceholder:
                    break
                case .screen(let displayID, _, _):
                    coordinator.selectedScreenID = displayID
                }
            }
        )

        return ObsidianGlassCard(cornerRadius: 16, padding: 11) {
            VStack(alignment: .leading, spacing: 5) {
                Text("外觀與快捷鍵")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)

                // 5 Slim Liquid-Glass Parameter Sliders
                VStack(spacing: 0) {
                    sliderRow(
                        label: "字體大小",
                        valueText: "\(Int(coordinator.appearance.fontSize)) pt"
                    ) {
                        LiquidGlassParameterSlider(
                            value: fontSizeBinding,
                            in: Double(OverlaySizeLimits.minFontSize)...Double(OverlaySizeLimits.maxFontSize),
                            step: 1,
                            kind: .fontSize,
                            accessibilityLabel: "字體大小",
                            valueFormatter: { "\(Int($0.rounded())) pt" }
                        )
                    }
                    .zIndex(1)

                    sliderRow(
                        label: "主稿寬度",
                        valueText: "\(Int(coordinator.appearance.primaryColumnWidth)) px"
                    ) {
                        LiquidGlassParameterSlider(
                            value: primaryColumnWidthBinding,
                            in: Double(OverlaySizeLimits.minPrimaryColumnWidth)...Double(OverlaySizeLimits.maxPrimaryColumnWidth),
                            step: 10,
                            kind: .primaryTextWidth,
                            accessibilityLabel: "主稿寬度（收窄閱讀區以減少眼球飄移）",
                            valueFormatter: { "\(Int($0.rounded())) px" }
                        )
                    }
                    .zIndex(2)

                    sliderRow(
                        label: "視窗寬度",
                        valueText: "\(Int(coordinator.appearance.panelWidth)) px"
                    ) {
                        LiquidGlassParameterSlider(
                            value: panelWidthBinding,
                            in: Double(OverlaySizeLimits.minWidth)...Double(OverlaySizeLimits.maxWidth),
                            step: 10,
                            kind: .panelWidth,
                            accessibilityLabel: "視窗寬度",
                            valueFormatter: { "\(Int($0.rounded())) px" }
                        )
                    }
                    .zIndex(3)

                    sliderWithTrailing(label: "視窗高度") {
                        LiquidGlassParameterSlider(
                            value: panelHeightBinding,
                            in: Double(OverlaySizeLimits.minHeight)...Double(OverlaySizeLimits.maxHeight),
                            step: 4,
                            kind: .panelHeight,
                            accessibilityLabel: "視窗高度",
                            valueFormatter: { "\(Int($0.rounded())) px" }
                        )
                    } trailing: {
                        ObsidianGlassSwitch(
                            isOn: autoHeightBinding,
                            onLabel: "自動",
                            offLabel: "固定",
                            accessibilityLabel: "自動調整視窗高度"
                        )
                        .help("開啟：單句過長自動增高；關閉：固定高度並縮字")
                    }
                    .zIndex(4)

                    sliderRow(
                        label: "視窗透明",
                        valueText: "\(Int((coordinator.appearance.backgroundOpacity * 100).rounded()))%"
                    ) {
                        LiquidGlassParameterSlider(
                            value: opacityBinding,
                            in: 20...100,
                            step: 5,
                            kind: .backgroundOpacity,
                            accessibilityLabel: "視窗透明度",
                            valueFormatter: { "\(Int($0.rounded()))%" }
                        )
                    }
                    .zIndex(5)

                    sliderWithTrailing(label: "發光邊框") {
                        LiquidGlassParameterSlider(
                            value: glowBinding,
                            in: 0...100,
                            step: 1,
                            kind: .glowIntensity,
                            accessibilityLabel: "發光邊框",
                            valueFormatter: { $0 < 0.5 ? "關閉" : "\(Int($0.rounded()))%" }
                        )
                    } trailing: {
                        ObsidianGlassSwitch(
                            isOn: glowEnabledBinding,
                            accessibilityLabel: "開關發光邊框"
                        )
                    }
                    .zIndex(6)
                }
                .zIndex(7)

                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 0.75)
                    .padding(.vertical, 1)

                // 兩側輔助顯示
                HStack(spacing: 8) {
                    Text("兩側輔助顯示")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.72))

                    Spacer()

                    ObsidianGlassTogglePill(
                        title: "左側：上一段",
                        isOn: $coordinator.appearance.context.showPreviousContext
                    )
                    ObsidianGlassTogglePill(
                        title: "右側：下一段",
                        isOn: $coordinator.appearance.context.showNextContext
                    )
                }

                // 顯示螢幕一鍵切換
                HStack(spacing: 8) {
                    Text("顯示螢幕")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.72))

                    Spacer(minLength: 6)

                    ObsidianGlassSegmentedControl(
                        selection: displaySelection,
                        options: options,
                        isCompact: true,
                        isOptionDisabled: { $0 == .externalPlaceholder },
                        helpForOption: { $0.tooltip },
                        titleForOption: { $0.title }
                    )
                    .fixedSize()
                }

                // 顯示／隱藏快捷鍵切換
                HStack(spacing: 8) {
                    Text("顯示／隱藏快捷鍵")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.72))

                    Spacer(minLength: 6)

                    ObsidianGlassSegmentedControl(
                        selection: $coordinator.hotKeyPreset,
                        options: HideHotKeyPreset.allCases,
                        isCompact: true,
                        titleForOption: { $0.displayTitle }
                    )
                    .fixedSize()
                }

                // 上／下一句全域快捷鍵切換
                HStack(spacing: 8) {
                    Text("上／下一句")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.72))

                    Spacer(minLength: 6)

                    ObsidianGlassSegmentedControl(
                        selection: $coordinator.stepHotKeyPreset,
                        options: StepHotKeyPreset.allCases,
                        isCompact: true,
                        titleForOption: { $0.displayTitle }
                    )
                    .fixedSize()
                }

                // 對螢幕擷取隱藏開關（輔助）
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Text("對螢幕擷取隱藏")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.72))

                        Text("輔助")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.55))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.06))
                            )
                    }
                    .help("嘗試對部分螢幕擷取隱藏；分享整個桌面前仍請先按快捷鍵隱藏")

                    Spacer()

                    ObsidianGlassSwitch(
                        isOn: $coordinator.excludeFromCaptureAuxiliary,
                        accessibilityLabel: "嘗試對螢幕擷取隱藏"
                    )
                }

                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(obsidianAmber)
                    Text("分享整個桌面前，先按 \(coordinator.hotKeyPreset.displayTitle) 隱藏提詞窗")
                        .font(.system(size: 10.5))
                        .foregroundStyle(obsidianAmber.opacity(0.90))
                        .lineLimit(1)
                }
                .padding(.top, 1)

                if !coordinator.hotKeyRegistered && !coordinator.hotKeyStatusMessage.isEmpty {
                    Text(coordinator.hotKeyStatusMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(obsidianRed)
                }

                if !coordinator.stepHotKeyRegistered && !coordinator.stepHotKeyStatusMessage.isEmpty {
                    Text(coordinator.stepHotKeyStatusMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(obsidianRed)
                }
            }
        }
    }

    private func sliderRow<SliderView: View>(
        label: String,
        valueText: String,
        @ViewBuilder slider: () -> SliderView
    ) -> some View {
        sliderWithTrailing(label: label, slider: slider) {
            Text(valueText)
                .font(ObsidianGlassFont.slashedZeroMono(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.70))
        }
    }

    private func sliderWithTrailing<SliderView: View, TrailingView: View>(
        label: String,
        @ViewBuilder slider: () -> SliderView,
        @ViewBuilder trailing: () -> TrailingView
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.72))
                .frame(width: 54, alignment: .leading)
            slider()
            trailing()
                .frame(width: 50, alignment: .trailing)
        }
    }
}
