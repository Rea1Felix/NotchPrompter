import NotchPrompterCore
import SwiftUI

/// Pitch-black notch-fused teleprompter overlay with restrained 4-layer prismatic glow,
/// top-pinned 3-column contextual reading stage beneath the camera notch, dual long-text
/// overflow handling (auto-expand or auto-fit scale), and a hover-revealed glass control dock.
public struct PrompterOverlayView: View {
    public let coordinator: TeleprompterCoordinator
    public let manualPhase: Double?
    public let forceHovered: Bool?

    @State private var measuredExpandStageHeight: CGFloat = 0

    public init(
        coordinator: TeleprompterCoordinator,
        manualPhase: Double? = nil,
        forceHovered: Bool? = nil
    ) {
        self.coordinator = coordinator
        self.manualPhase = manualPhase
        self.forceHovered = forceHovered
    }

    public var body: some View {
        let bleed = coordinator.overlayBleedInsets
        let isDocked = coordinator.dockMode == .dockedToNotch && coordinator.notchMetrics.hasNotch
        let effectiveHovered = forceHovered ?? coordinator.isOverlayHovered
        let hasLiveMotion = coordinator.isVoiceFollowing && !coordinator.isPaused && !coordinator.isCompleted
        let isGlowActive = coordinator.appearance.glow.isEnabled && !coordinator.isPaused && !coordinator.isCompleted
        let effectiveGlow = resolvedGlowMultiplier(hasLiveMotion: hasLiveMotion, isGlowActive: isGlowActive)
        let maxCardHeight: CGFloat? = effectiveHovered
            ? nil
            : (coordinator.appearance.overflowMode == .autoExpandHeight
                ? OverlaySizeLimits.maxAutoExpandedHeight
                : coordinator.appearance.panelHeight)

        PrismaticGlowContainer(
            shape: NotchFusedShape(docked: isDocked),
            fillColor: Color.black.opacity(coordinator.appearance.backgroundOpacity),
            glowIntensity: effectiveGlow,
            speed: hasLiveMotion ? PrismaticGlowTiming.defaultSpeed : 0.0,
            isActive: isGlowActive,
            audioBoost: hasLiveMotion ? Double(coordinator.audioLevel) * 0.25 : 0.0,
            pulseTrigger: coordinator.sentencePulseCounter,
            manualPhase: manualPhase ?? (hasLiveMotion ? nil : 0.08),
            showTopSheen: true,
            glowBleedPadding: 0
        ) {
            innerCard(isDocked: isDocked, effectiveHovered: effectiveHovered)
                .frame(width: coordinator.appearance.panelWidth)
                .frame(minHeight: coordinator.appearance.panelHeight, maxHeight: maxCardHeight, alignment: .top)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    coordinator.handleOverlayMeasuredHeight(newHeight)
                }
        }
        .padding(.top, bleed.top)
        .padding(.leading, bleed.left)
        .padding(.bottom, bleed.bottom)
        .padding(.trailing, bleed.right)
    }

    private func resolvedGlowMultiplier(hasLiveMotion: Bool, isGlowActive: Bool) -> Double {
        let base = coordinator.appearance.glow.effectiveMultiplier
        guard base > 0.001 else { return 0.0 }
        if hasLiveMotion { return base }
        if coordinator.isManualOnlyMode && isGlowActive { return base * 0.80 }
        if coordinator.isCompleted { return base * 0.85 }
        if coordinator.isPaused { return base * 0.55 }
        return base * 0.70
    }

    @ViewBuilder
    private func innerCard(isDocked: Bool, effectiveHovered: Bool) -> some View {
        let topEarPadding = isDocked ? 24.0 : 18.0
        let sideHorizontalPadding = isDocked ? 24.0 : 20.0
        let appearance = coordinator.appearance
        let bottomPad = resolvedBottomContentPadding(effectiveHovered: effectiveHovered)

        VStack(alignment: .leading, spacing: isDocked ? 4 : 6) {
            if isDocked && coordinator.notchMetrics.hasNotch {
                dockedNotchEarRow
                    .padding(.horizontal, topEarPadding)
            } else {
                detachedHeaderRow
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
            }

            readingStage(
                isDocked: isDocked,
                horizontalPadding: sideHorizontalPadding,
                effectiveHovered: effectiveHovered,
                bottomPad: bottomPad
            )
            .padding(.horizontal, sideHorizontalPadding)
        }
        .padding(.bottom, bottomPad)
        .frame(maxWidth: .infinity, minHeight: appearance.panelHeight, alignment: .top)
        .overlay(alignment: .bottom) {
            bottomChromeOverlay(effectiveHovered: effectiveHovered, sideHorizontalPadding: sideHorizontalPadding)
        }
    }

    private func resolvedBottomContentPadding(effectiveHovered: Bool) -> CGFloat {
        if effectiveHovered { return 60 }
        if coordinator.isPaused && !coordinator.isCompleted && !coordinator.sentences.isEmpty { return 46 }
        return 20
    }

    @ViewBuilder
    private func bottomChromeOverlay(effectiveHovered: Bool, sideHorizontalPadding: CGFloat) -> some View {
        VStack(spacing: 6) {
            if !effectiveHovered && coordinator.isPaused && !coordinator.isCompleted && !coordinator.sentences.isEmpty {
                pausedResumePill
            }
            if effectiveHovered {
                hoverGlassDock
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            if !coordinator.sentences.isEmpty {
                progressHairline
                    .padding(.horizontal, sideHorizontalPadding)
            }
        }
        .padding(.bottom, 8)
        .animation(.easeOut(duration: 0.16), value: effectiveHovered)
    }

    private var pausedResumePill: some View {
        Button { coordinator.resumeVoiceFollow() } label: {
            HStack(spacing: 5) {
                Image(systemName: "play.fill").font(.system(size: 9, weight: .semibold))
                Text("已暫停 · 點擊繼續跟讀").font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(Color(red: 0.99, green: 0.72, blue: 0.38))
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(LinearGradient(
                colors: [Color(red: 0.14, green: 0.10, blue: 0.07), Color(red: 0.08, green: 0.06, blue: 0.05)],
                startPoint: .top, endPoint: .bottom
            )))
            .overlay(Capsule(style: .continuous).strokeBorder(LinearGradient(
                colors: [Color(red: 0.99, green: 0.68, blue: 0.30).opacity(0.60), Color(red: 0.99, green: 0.68, blue: 0.30).opacity(0.18)],
                startPoint: .top, endPoint: .bottom
            ), lineWidth: 0.9))
            .shadow(color: Color.black.opacity(0.45), radius: 5, y: 2)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Top Rows

    private var dockedNotchEarRow: some View {
        let earHeight = max(32, coordinator.notchMetrics.notchHeight)
        let centerGapWidth = max(120, coordinator.notchMetrics.notchWidth + 18)

        return HStack(spacing: 0) {
            statusPill.frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: centerGapWidth, height: earHeight)
            rightCounterAndHotKey.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: earHeight)
    }

    private var detachedHeaderRow: some View {
        HStack(spacing: 8) {
            statusPill
            Spacer(minLength: 8)
            rightCounterAndHotKey
        }
    }

    @ViewBuilder
    private var statusPill: some View {
        if coordinator.isCompleted {
            statusBadge(color: .mint, text: "完成")
        } else if coordinator.isVoiceFollowing && !coordinator.isPaused {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6.5, height: 6.5)
                    .scaleEffect(1.0 + CGFloat(coordinator.audioLevel) * 0.45)
                    .animation(.easeOut(duration: 0.12), value: coordinator.audioLevel)
                AudioWaveformBars(level: coordinator.audioLevel)
                Text("跟讀中")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.green)
            }
        } else if coordinator.isManualOnlyMode && !coordinator.isPaused {
            statusBadge(dotColor: Color(red: 0.35, green: 0.68, blue: 1.0), textColor: Color(red: 0.45, green: 0.74, blue: 1.0), text: "手動")
        } else {
            statusBadge(color: .orange, text: "已暫停")
        }
    }

    private func statusBadge(color: Color, text: String) -> some View {
        statusBadge(dotColor: color, textColor: color, text: text)
    }

    private func statusBadge(dotColor: Color, textColor: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(dotColor).frame(width: 6.5, height: 6.5)
            Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(textColor)
        }
    }

    private var rightCounterAndHotKey: some View {
        let reading = coordinator.readingContext
        return HStack(spacing: 6) {
            if !reading.isEmpty {
                Text(String(format: "%02d / %02d", reading.displayNumber, reading.totalCount))
                    .font(ObsidianGlassFont.slashedZeroMono(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.86))
            }

            Text(coordinator.hotKeyPreset.displayTitle)
                .font(ObsidianGlassFont.slashedZeroMono(size: 10, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.72))
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule(style: .continuous).fill(LinearGradient(
                    colors: [Color(red: 0.07, green: 0.075, blue: 0.085), Color(red: 0.105, green: 0.115, blue: 0.13)],
                    startPoint: .top, endPoint: .bottom
                )))
                .overlay(Capsule(style: .continuous).strokeBorder(LinearGradient(
                    colors: [Color(red: 0.24, green: 0.25, blue: 0.28), Color(red: 0.14, green: 0.15, blue: 0.17)],
                    startPoint: .top, endPoint: .bottom
                ), lineWidth: 0.75))
        }
    }

    // MARK: - Top-Pinned 3-Column Contextual Reading Stage

    @ViewBuilder
    private func readingStage(
        isDocked: Bool,
        horizontalPadding: CGFloat,
        effectiveHovered: Bool,
        bottomPad: CGFloat
    ) -> some View {
        let appearance = coordinator.appearance
        let reading = coordinator.readingContext
        let stageWidth = max(260, appearance.panelWidth - horizontalPadding * 2)
        let headerOccupiedHeight: CGFloat = isDocked ? (max(32, coordinator.notchMetrics.notchHeight) + 4) : 36

        if reading.isEmpty {
            Text("尚未載入講稿")
                .font(.system(size: appearance.fontSize, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .top)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        } else if reading.isCompleted {
            VStack(spacing: 6) {
                Text("稿件已讀完")
                    .font(.system(size: appearance.fontSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)

                Text("可點選「上一句」或「重置進度」重新開始")
                    .font(.system(size: max(11.0, min(appearance.fontSize * 0.62, appearance.fontSize - 1.0)), weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.46))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(.top, 8)
        } else if appearance.overflowMode == .autoExpandHeight {
            let maxExpandStageHeight = max(80, OverlaySizeLimits.maxAutoExpandedHeight - headerOccupiedHeight - bottomPad)
            if measuredExpandStageHeight > maxExpandStageHeight + 1 {
                ScrollView(.vertical, showsIndicators: false) {
                    measuredExpandColumns(stageWidth: stageWidth, reading: reading)
                        .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, minHeight: maxExpandStageHeight, maxHeight: maxExpandStageHeight, alignment: .top)
            } else {
                measuredExpandColumns(stageWidth: stageWidth, reading: reading)
                    .frame(maxWidth: .infinity, maxHeight: maxExpandStageHeight, alignment: .top)
                    .clipped()
            }
        } else {
            let autoFitBottomReserve = effectiveHovered ? 20 : bottomPad
            let stageHeightBudget = max(44, appearance.panelHeight - headerOccupiedHeight - autoFitBottomReserve)
            autoFitStage(stageWidth: stageWidth, stageHeightBudget: stageHeightBudget, reading: reading)
        }
    }

    @ViewBuilder
    private func autoFitStage(
        stageWidth: CGFloat,
        stageHeightBudget: CGFloat,
        reading: ReadingContextSnapshot
    ) -> some View {
        let appearance = coordinator.appearance
        let minFitScale = min(0.90, max(0.42, 8.8 / max(10, appearance.fontSize)))
        let probeFontSize = min(appearance.fontSize, appearance.fontSize * minFitScale + 0.8)
        let layout = OverlayColumnLayout.compute(
            stageWidth: stageWidth,
            preferredCenterWidth: appearance.primaryColumnWidth,
            showPreviousContext: appearance.context.showPreviousContext,
            showNextContext: appearance.context.showNextContext,
            dividerSlotWidth: 20.5
        )

        ViewThatFits(in: .vertical) {
            ZStack(alignment: .top) {
                // Untruncated minimum-scale probe prevents ViewThatFits from selecting truncated Child 1.
                Text(reading.currentText)
                    .font(.system(size: probeFontSize, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .frame(width: layout.centerWidth)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .accessibilityHidden(true)

                contextualColumns(
                    stageWidth: stageWidth,
                    reading: reading,
                    fitScaleFactor: minFitScale,
                    stageHeightBudget: stageHeightBudget
                )
                .frame(maxWidth: .infinity, maxHeight: stageHeightBudget, alignment: .top)
            }
            .frame(maxWidth: .infinity, alignment: .top)

            ScrollView(.vertical, showsIndicators: false) {
                contextualColumns(stageWidth: stageWidth, reading: reading, fitScaleFactor: nil, stageHeightBudget: nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, minHeight: stageHeightBudget, maxHeight: stageHeightBudget, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: stageHeightBudget, alignment: .top)
    }

    private func measuredExpandColumns(stageWidth: CGFloat, reading: ReadingContextSnapshot) -> some View {
        contextualColumns(stageWidth: stageWidth, reading: reading, fitScaleFactor: nil, stageHeightBudget: nil)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { newHeight in
                measuredExpandStageHeight = newHeight
            }
    }

    @ViewBuilder
    private func contextualColumns(
        stageWidth: CGFloat,
        reading: ReadingContextSnapshot,
        fitScaleFactor: CGFloat?,
        stageHeightBudget: CGFloat?
    ) -> some View {
        let appearance = coordinator.appearance
        let showLeft = appearance.context.showPreviousContext
        let showRight = appearance.context.showNextContext
        let wingFontSize = max(9.0, min(appearance.fontSize * 0.65, appearance.fontSize - 1.0))
        let shouldFitScale = fitScaleFactor != nil
        let legibilityShadow: Color = appearance.backgroundOpacity < 0.85 ? Color.black.opacity(0.65) : .clear
        let layout = OverlayColumnLayout.compute(
            stageWidth: stageWidth,
            preferredCenterWidth: appearance.primaryColumnWidth,
            showPreviousContext: showLeft,
            showNextContext: showRight,
            dividerSlotWidth: 20.5
        )

        HStack(alignment: .top, spacing: 0) {
            if layout.leadingEmptyWidth > 0.5 {
                Color.clear.frame(width: layout.leadingEmptyWidth, height: 1)
            }

            if showLeft {
                wingColumn(
                    label: "上一句",
                    text: reading.previousText,
                    wingFontSize: wingFontSize,
                    opacity: reading.hasPrevious ? 0.46 : 0.22,
                    width: layout.leftWingWidth,
                    shouldFitScale: shouldFitScale,
                    stageHeightBudget: stageHeightBudget,
                    shadowColor: legibilityShadow
                )
                columnHairline.padding(.horizontal, 10)
            }

            primarySentenceView(
                reading: reading,
                fontSize: appearance.fontSize,
                width: layout.centerWidth,
                fitScaleFactor: fitScaleFactor,
                stageHeightBudget: stageHeightBudget,
                shadowColor: legibilityShadow
            )

            if showRight {
                columnHairline.padding(.horizontal, 10)
                wingColumn(
                    label: "下一句",
                    text: reading.nextText,
                    wingFontSize: wingFontSize,
                    opacity: 0.48,
                    width: layout.rightWingWidth,
                    shouldFitScale: shouldFitScale,
                    stageHeightBudget: stageHeightBudget,
                    shadowColor: legibilityShadow
                )
            }

            if layout.trailingEmptyWidth > 0.5 {
                Color.clear.frame(width: layout.trailingEmptyWidth, height: 1)
            }
        }
        .frame(width: stageWidth, alignment: .top)
    }

    @ViewBuilder
    private func primarySentenceView(
        reading: ReadingContextSnapshot,
        fontSize: CGFloat,
        width: CGFloat,
        fitScaleFactor: CGFloat?,
        stageHeightBudget: CGFloat?,
        shadowColor: Color
    ) -> some View {
        let baseText = Text(reading.currentText)
            .id(reading.safeIndex)
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .shadow(color: shadowColor, radius: 2, y: 1)
            .transition(.opacity)
            .animation(.easeOut(duration: 0.16), value: reading.safeIndex)

        if let fitScaleFactor, let stageHeightBudget {
            baseText
                .lineLimit(nil)
                .minimumScaleFactor(fitScaleFactor)
                .allowsTightening(true)
                .frame(width: width, alignment: .top)
                .frame(maxHeight: stageHeightBudget, alignment: .top)
        } else {
            baseText
                .frame(width: width, alignment: .top)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func wingColumn(
        label: String,
        text: String,
        wingFontSize: CGFloat,
        opacity: Double,
        width: CGFloat,
        shouldFitScale: Bool,
        stageHeightBudget: CGFloat?,
        shadowColor: Color
    ) -> some View {
        let baseText = Text(text)
            .font(.system(size: wingFontSize, weight: .regular))
            .foregroundStyle(Color.white.opacity(opacity))
            .multilineTextAlignment(.leading)
            .lineLimit(5)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .shadow(color: shadowColor, radius: 2, y: 1)

        let column = VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.32))
            if shouldFitScale {
                baseText.minimumScaleFactor(0.75)
            } else {
                baseText.fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: width, alignment: .topLeading)

        if shouldFitScale, let stageHeightBudget {
            column.frame(maxHeight: stageHeightBudget, alignment: .topLeading)
        } else {
            column
        }
    }

    private var columnHairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.10))
            .frame(width: 0.5, height: 34)
            .padding(.top, 2)
    }

    private var progressHairline: some View {
        ObsidianGlassProgressBar(fraction: coordinator.readingContext.progressFraction, height: 2.5)
    }

    // MARK: - Hover Glass Dock

    private var hoverGlassDock: some View {
        HStack(spacing: 6) {
            ObsidianGlassIconButton(
                systemName: "chevron.left",
                helpText: "上一句（\(coordinator.stepHotKeyPreset.previousTitle)）",
                size: 26,
                isDisabled: coordinator.sentences.isEmpty || (coordinator.currentIndex == 0 && !coordinator.isCompleted)
            ) { coordinator.stepPrevious() }

            if coordinator.isVoiceFollowing && !coordinator.isPaused {
                ObsidianGlassIconButton(systemName: "pause.fill", helpText: "暫停跟讀", size: 26, isAccent: true) {
                    coordinator.pauseVoiceFollow()
                }
            } else {
                ObsidianGlassIconButton(
                    systemName: "play.fill",
                    helpText: "繼續語音跟讀",
                    size: 26,
                    isAccent: true,
                    isDisabled: coordinator.sentences.isEmpty
                ) { coordinator.resumeVoiceFollow() }
            }

            ObsidianGlassIconButton(
                systemName: "chevron.right",
                helpText: "下一句（\(coordinator.stepHotKeyPreset.nextTitle)）",
                size: 26,
                isDisabled: coordinator.sentences.isEmpty || coordinator.isCompleted
            ) { coordinator.stepNext() }

            Rectangle()
                .fill(ObsidianGlassPalette.innerBevel)
                .frame(width: 1, height: 14)
                .padding(.horizontal, 1)

            ObsidianGlassIconButton(
                systemName: "textformat.size.smaller",
                helpText: "縮小字體",
                size: 26,
                isDisabled: coordinator.appearance.fontSize <= OverlaySizeLimits.minFontSize
            ) { coordinator.decreaseFontSize() }

            ObsidianGlassIconButton(
                systemName: "textformat.size.larger",
                helpText: "放大字體",
                size: 26,
                isDisabled: coordinator.appearance.fontSize >= OverlaySizeLimits.maxFontSize
            ) { coordinator.increaseFontSize() }

            ObsidianGlassIconButton(
                systemName: "arrow.counterclockwise",
                helpText: "重置進度（回到第 1 句）",
                size: 26,
                isDisabled: coordinator.sentences.isEmpty
            ) { coordinator.resetToStart() }

            ObsidianGlassIconButton(
                systemName: "eye.slash.fill",
                helpText: "隱藏提詞窗（\(coordinator.hotKeyPreset.displayTitle)）",
                size: 26
            ) { coordinator.hideOverlay() }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule(style: .continuous).fill(LinearGradient(
            colors: [ObsidianGlassPalette.housingTop, ObsidianGlassPalette.housingMid, ObsidianGlassPalette.housingBottom],
            startPoint: .top, endPoint: .bottom
        )))
        .overlay(Capsule(style: .continuous).strokeBorder(LinearGradient(
            colors: [ObsidianGlassPalette.topSpecularHairline, ObsidianGlassPalette.innerBevel, ObsidianGlassPalette.bottomLip],
            startPoint: .top, endPoint: .bottom
        ), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.65), radius: 10, y: 4)
    }
}

private struct AudioWaveformBars: View {
    let level: Float

    var body: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<5, id: \.self) { idx in
                let centerBias: Float = idx == 2 ? 0.14 : (idx == 1 || idx == 3 ? 0.28 : 0.44)
                let active = level >= centerBias
                let height: CGFloat = active ? CGFloat(6 + Int(min(1, level) * 7) - abs(idx - 2) * 2) : CGFloat(3.5)
                RoundedRectangle(cornerRadius: 1)
                    .fill(active ? Color.green : Color.white.opacity(0.24))
                    .frame(width: 2, height: max(3, height))
                    .animation(.easeOut(duration: 0.1), value: level)
            }
        }
    }
}
