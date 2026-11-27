import CoreGraphics
import NotchPrompterCore
import SwiftUI

/// Right WYSIWYG notch preview and Liquid-Glass hardware parameter rack.
struct AppearanceControlPane: View {
    @Bindable var coordinator: TeleprompterCoordinator

    @State private var isAdvancedExpanded = false

    private let obsidianAmber = Color(red: 0.99, green: 0.72, blue: 0.36)
    private let obsidianRed = Color(red: 0.98, green: 0.40, blue: 0.42)

    var body: some View {
        VStack(spacing: 8) {
            previewCardSection
            appearanceAndHotKeyCard
                .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var previewCardSection: some View {
        LiveNotchPreviewCard(
            appearance: coordinator.appearance,
            readingContext: coordinator.readingContext,
            hotKeyLabel: coordinator.hotKeyPreset.displayTitle,
            hasNotch: coordinator.selectedScreenHasNotch,
            isVoiceFollowing: coordinator.isVoiceFollowing,
            isPaused: coordinator.isPaused
        )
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
        let glowBinding = Binding<Double>(
            get: { coordinator.appearance.glow.effectiveMultiplier * 100.0 },
            set: { coordinator.appearance.glow.setLevel($0 / 100.0) }
        )
        let glowEnabledBinding = Binding<Bool>(
            get: { coordinator.appearance.glow.isEnabled },
            set: { coordinator.appearance.glow.setEnabled($0) }
        )

        let selectedScreenName: String = {
            if let screenID = coordinator.selectedScreenID,
               let screen = coordinator.availableScreens.first(where: { $0.id == screenID }) {
                return screen.localizedName
            }
            return "自動（內建瀏海）"
        }()

        return ObsidianGlassCard(cornerRadius: 16, padding: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("外觀與快捷鍵")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)

                // 5 Liquid Glass Parameter Sliders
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

                    sliderRow(
                        label: "視窗高度",
                        valueText: "\(Int(coordinator.appearance.panelHeight)) px"
                    ) {
                        LiquidGlassParameterSlider(
                            value: panelHeightBinding,
                            in: Double(OverlaySizeLimits.minHeight)...Double(OverlaySizeLimits.maxHeight),
                            step: 4,
                            kind: .panelHeight,
                            accessibilityLabel: "視窗高度",
                            valueFormatter: { "\(Int($0.rounded())) px" }
                        )
                    }
                    .zIndex(4)

                    HStack(spacing: 8) {
                        Text("發光邊框")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.72))
                            .frame(width: 54, alignment: .leading)

                        LiquidGlassParameterSlider(
                            value: glowBinding,
                            in: 0...100,
                            step: 1,
                            kind: .glowIntensity,
                            accessibilityLabel: "發光邊框",
                            valueFormatter: { $0 < 0.5 ? "關閉" : "\(Int($0.rounded()))%" }
                        )

                        ObsidianGlassTogglePill(
                            title: coordinator.appearance.glow.isEnabled ? "開啟" : "關閉",
                            isOn: glowEnabledBinding,
                            showCheckmark: false,
                            compactWidth: 50
                        )
                    }
                    .zIndex(5)
                }
                .zIndex(6)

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
                .padding(.top, 1)

                // Custom Obsidian Menu Pickers
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("顯示螢幕")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.58))

                        Menu {
                            Button {
                                coordinator.selectedScreenID = nil
                            } label: {
                                menuSelectionItem(title: "自動（內建瀏海）", isSelected: coordinator.selectedScreenID == nil)
                            }

                            if !coordinator.availableScreens.isEmpty {
                                Divider()
                            }

                            ForEach(coordinator.availableScreens) { screen in
                                Button {
                                    coordinator.selectedScreenID = screen.id
                                } label: {
                                    menuSelectionItem(
                                        title: screen.localizedName,
                                        isSelected: coordinator.selectedScreenID == screen.id
                                    )
                                }
                            }
                        } label: {
                            menuLabelChrome(title: selectedScreenName)
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("顯示／隱藏快捷鍵")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.58))

                        Menu {
                            ForEach(HideHotKeyPreset.allCases) { preset in
                                Button {
                                    coordinator.hotKeyPreset = preset
                                } label: {
                                    menuSelectionItem(
                                        title: preset.pickerLabel,
                                        isSelected: coordinator.hotKeyPreset == preset
                                    )
                                }
                            }
                        } label: {
                            menuLabelChrome(title: coordinator.hotKeyPreset.pickerLabel)
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                    }
                    .frame(maxWidth: .infinity)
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

                if !coordinator.hotKeyRegistered && !coordinator.hotKeyStatusMessage.isEmpty {
                    Text(coordinator.hotKeyStatusMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(obsidianRed)
                }

                DisclosureGroup("進階選項", isExpanded: $isAdvancedExpanded) {
                    HStack(spacing: 8) {
                        ObsidianGlassTogglePill(
                            title: "輔助：嘗試對螢幕擷取隱藏",
                            isOn: $coordinator.excludeFromCaptureAuxiliary
                        )
                        Spacer()
                    }
                    .padding(.top, 4)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.65))
                .tint(ObsidianGlassPalette.emissiveIce)
            }
        }
    }

    private func menuLabelChrome(title: String) -> some View {
        ObsidianGlassMenuChrome(isCompact: true) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.65))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func menuSelectionItem(title: String, isSelected: Bool) -> some View {
        if isSelected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    private func sliderRow<SliderView: View>(
        label: String,
        valueText: String,
        @ViewBuilder slider: () -> SliderView
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.white.opacity(0.72))
                .frame(width: 54, alignment: .leading)

            slider()

            Text(valueText)
                .font(ObsidianGlassFont.slashedZeroMono(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.70))
                .frame(width: 50, alignment: .trailing)
        }
    }
}
