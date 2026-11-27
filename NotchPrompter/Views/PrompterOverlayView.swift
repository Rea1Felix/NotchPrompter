import NotchPrompterCore
import SwiftUI

/// Pitch-black notch-fused teleprompter overlay with restrained 4-layer prismatic glow,
/// configurable 3-column contextual reading stage (previous / current / next),
/// and a hover-revealed glass control dock.
public struct PrompterOverlayView: View {
    public let coordinator: TeleprompterCoordinator
    public let manualPhase: Double?
    public let forceHovered: Bool?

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
        let isGlowActive = coordinator.isGlowEnabled && !coordinator.isPaused && !coordinator.isCompleted
        let effectiveGlow = resolvedGlowMultiplier(
            hasLiveMotion: hasLiveMotion,
            isGlowActive: isGlowActive
        )

        PrismaticGlowContainer(
            shape: NotchFusedShape(docked: isDocked),
            fillColor: .black,
            glowIntensity: effectiveGlow,
            speed: hasLiveMotion ? SpectralLightMap.defaultSpeed : 0.0,
            isActive: isGlowActive,
            audioBoost: hasLiveMotion ? Double(coordinator.audioLevel) * 0.25 : 0.0,
            pulseTrigger: coordinator.sentencePulseCounter,
            manualPhase: manualPhase ?? (hasLiveMotion ? nil : 0.08),
            showTopSheen: true,
            glowBleedPadding: 0
        ) {
            innerCard(isDocked: isDocked, effectiveHovered: effectiveHovered)
                .frame(width: coordinator.panelWidth)
                .frame(
                    minHeight: coordinator.panelHeight,
                    maxHeight: effectiveHovered ? nil : coordinator.panelHeight
                )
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
        let base = coordinator.effectiveGlowMultiplier
        guard base > 0.001 else { return 0.0 }
        if hasLiveMotion {
            return base
        }
        if coordinator.isManualOnlyMode && isGlowActive {
            return base * 0.80
        }
        if coordinator.isCompleted {
            return base * 0.85
        }
        if coordinator.isPaused {
            return base * 0.55
        }
        return base * 0.70
    }

    @ViewBuilder
    private func innerCard(isDocked: Bool, effectiveHovered: Bool) -> some View {
        let topEarPadding = isDocked ? 24.0 : 18.0
        let sideHorizontalPadding = isDocked ? 24.0 : 20.0

        VStack(spacing: 8) {
            if isDocked && coordinator.notchMetrics.hasNotch {
                dockedNotchEarRow
                    .padding(.horizontal, topEarPadding)
            } else {
                detachedHeaderRow
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
            }

            readingStage(isDocked: isDocked, horizontalPadding: sideHorizontalPadding)
                .padding(.horizontal, sideHorizontalPadding)
                .frame(maxHeight: .infinity)

            if !effectiveHovered && coordinator.isPaused && !coordinator.isCompleted && !coordinator.sentences.isEmpty {
                Button {
                    coordinator.resumeVoiceFollow()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .semibold))
                        Text("已暫停 · 點擊繼續跟讀")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(Color(red: 0.99, green: 0.72, blue: 0.38))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.14, green: 0.10, blue: 0.07),
                                        Color(red: 0.08, green: 0.06, blue: 0.05)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.99, green: 0.68, blue: 0.30).opacity(0.60),
                                        Color(red: 0.99, green: 0.68, blue: 0.30).opacity(0.18)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.9
                            )
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 5, y: 2)
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if effectiveHovered {
                hoverGlassDock
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .padding(.bottom, effectiveHovered ? 12 : 12)
        .animation(.easeOut(duration: 0.16), value: effectiveHovered)
    }

    // MARK: - Top Rows

    private var dockedNotchEarRow: some View {
        let earHeight = max(32, coordinator.notchMetrics.notchHeight)
        let centerGapWidth = max(120, coordinator.notchMetrics.notchWidth + 18)

        return HStack(spacing: 0) {
            statusPill
                .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear
                .frame(width: centerGapWidth, height: earHeight)

            rightCounterAndHotKey
                .frame(maxWidth: .infinity, alignment: .trailing)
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
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.mint)
                    .frame(width: 6.5, height: 6.5)
                Text("完成")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.mint)
            }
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
            HStack(spacing: 5) {
                Circle()
                    .fill(Color(red: 0.35, green: 0.68, blue: 1.0))
                    .frame(width: 6.5, height: 6.5)
                Text("手動")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(red: 0.45, green: 0.74, blue: 1.0))
            }
        } else {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color.orange)
                    .frame(width: 6.5, height: 6.5)
                Text("已暫停")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.orange)
            }
        }
    }

    private var rightCounterAndHotKey: some View {
        HStack(spacing: 6) {
            if !coordinator.sentences.isEmpty {
                Text(String(format: "%02d / %02d", coordinator.displaySentenceNumber, coordinator.sentences.count))
                    .font(ObsidianGlassFont.slashedZeroMono(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.86))
            }

            Text(coordinator.hotKeyPreset.displayTitle)
                .font(ObsidianGlassFont.slashedZeroMono(size: 10, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.72))
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.07, green: 0.075, blue: 0.085),
                                    Color(red: 0.105, green: 0.115, blue: 0.13)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.24, green: 0.25, blue: 0.28),
                                    Color(red: 0.14, green: 0.15, blue: 0.17)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                )
        }
    }

    // MARK: - 3-Column Contextual Reading Stage

    private func readingStage(isDocked: Bool, horizontalPadding: CGFloat) -> some View {
        let stageWidth = max(260, coordinator.panelWidth - horizontalPadding * 2)

        return VStack(spacing: 8) {
            if coordinator.sentences.isEmpty {
                Spacer(minLength: 0)
                Text("尚未載入講稿")
                    .font(.system(size: coordinator.fontSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            } else if coordinator.isCompleted {
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    Text("稿件已讀完")
                        .font(.system(size: coordinator.fontSize, weight: .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("可點選「上一句」或「重置進度」重新開始")
                        .font(.system(size: max(12.5, coordinator.fontSize * 0.62), weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                progressHairline
            } else {
                let safeIndex = min(max(0, coordinator.currentIndex), coordinator.sentences.count - 1)
                let prevText = safeIndex > 0 ? coordinator.sentences[safeIndex - 1].text : "—"
                let hasPrevious = safeIndex > 0
                let currText = coordinator.sentences[safeIndex].text
                let nextText = safeIndex + 1 < coordinator.sentences.count
                    ? coordinator.sentences[safeIndex + 1].text
                    : "（最後一句）"

                ViewThatFits(in: .vertical) {
                    contextualColumns(
                        stageWidth: stageWidth,
                        safeIndex: safeIndex,
                        prevText: prevText,
                        hasPrevious: hasPrevious,
                        currText: currText,
                        nextText: nextText
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                    ScrollView(.vertical, showsIndicators: false) {
                        contextualColumns(
                            stageWidth: stageWidth,
                            safeIndex: safeIndex,
                            prevText: prevText,
                            hasPrevious: hasPrevious,
                            currText: currText,
                            nextText: nextText
                        )
                        .padding(.vertical, 2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                progressHairline
            }
        }
    }

    @ViewBuilder
    private func contextualColumns(
        stageWidth: CGFloat,
        safeIndex: Int,
        prevText: String,
        hasPrevious: Bool,
        currText: String,
        nextText: String
    ) -> some View {
        let showLeft = coordinator.showPreviousContext
        let showRight = coordinator.showNextContext
        let wingFontSize = max(12, coordinator.fontSize * 0.60)
        let layout = OverlayColumnLayout.compute(
            stageWidth: stageWidth,
            preferredCenterWidth: coordinator.primaryColumnWidth,
            showPreviousContext: showLeft,
            showNextContext: showRight,
            dividerSlotWidth: 20.5
        )

        HStack(alignment: .center, spacing: 0) {
            if layout.leadingEmptyWidth > 0.5 {
                Color.clear
                    .frame(width: layout.leadingEmptyWidth, height: 1)
            }

            if showLeft {
                VStack(alignment: .leading, spacing: 3) {
                    Text("上一句")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.32))
                    Text(prevText)
                        .font(.system(size: wingFontSize, weight: .regular))
                        .foregroundStyle(Color.white.opacity(hasPrevious ? 0.46 : 0.22))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: layout.leftWingWidth, alignment: .leading)

                columnHairline
                    .padding(.horizontal, 10)
            }

            Text(currText)
                .id(safeIndex)
                .font(.system(size: coordinator.fontSize, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .frame(width: layout.centerWidth, alignment: .center)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .animation(.easeOut(duration: 0.2), value: safeIndex)

            if showRight {
                columnHairline
                    .padding(.horizontal, 10)

                VStack(alignment: .leading, spacing: 3) {
                    Text("下一句")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.32))
                    Text(nextText)
                        .font(.system(size: wingFontSize, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.48))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: layout.rightWingWidth, alignment: .leading)
            }

            if layout.trailingEmptyWidth > 0.5 {
                Color.clear
                    .frame(width: layout.trailingEmptyWidth, height: 1)
            }
        }
        .frame(width: stageWidth)
    }

    private var columnHairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.10))
            .frame(width: 0.5)
            .frame(minHeight: 28, maxHeight: 72)
    }

    private var progressHairline: some View {
        let total = max(1, coordinator.sentences.count)
        let fraction = coordinator.isCompleted
            ? 1.0
            : min(1.0, max(0.0, Double(coordinator.displaySentenceNumber) / Double(total)))

        return ObsidianGlassProgressBar(fraction: fraction, height: 2.5)
    }

    // MARK: - Hover Glass Dock

    private var hoverGlassDock: some View {
        HStack(spacing: 6) {
            ObsidianGlassIconButton(
                systemName: "chevron.left",
                helpText: "上一句",
                size: 26,
                isDisabled: coordinator.sentences.isEmpty || (coordinator.currentIndex == 0 && !coordinator.isCompleted)
            ) {
                coordinator.stepPrevious()
            }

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
                ) {
                    coordinator.resumeVoiceFollow()
                }
            }

            ObsidianGlassIconButton(
                systemName: "chevron.right",
                helpText: "下一句",
                size: 26,
                isDisabled: coordinator.sentences.isEmpty || coordinator.isCompleted
            ) {
                coordinator.stepNext()
            }

            Rectangle()
                .fill(ObsidianGlassPalette.innerBevel)
                .frame(width: 1, height: 14)
                .padding(.horizontal, 1)

            ObsidianGlassIconButton(
                systemName: "textformat.size.smaller",
                helpText: "縮小字體",
                size: 26,
                isDisabled: coordinator.fontSize <= 16
            ) {
                coordinator.decreaseFontSize()
            }

            ObsidianGlassIconButton(
                systemName: "textformat.size.larger",
                helpText: "放大字體",
                size: 26,
                isDisabled: coordinator.fontSize >= 36
            ) {
                coordinator.increaseFontSize()
            }

            ObsidianGlassIconButton(
                systemName: "arrow.counterclockwise",
                helpText: "重置進度（回到第 1 句）",
                size: 26,
                isDisabled: coordinator.sentences.isEmpty
            ) {
                coordinator.resetToStart()
            }

            ObsidianGlassIconButton(
                systemName: "eye.slash.fill",
                helpText: "隱藏提詞窗（\(coordinator.hotKeyPreset.displayTitle)）",
                size: 26
            ) {
                coordinator.hideOverlay()
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            ObsidianGlassPalette.housingTop,
                            ObsidianGlassPalette.housingMid,
                            ObsidianGlassPalette.housingBottom
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            ObsidianGlassPalette.topSpecularHairline,
                            ObsidianGlassPalette.innerBevel,
                            ObsidianGlassPalette.bottomLip
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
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
                let height: CGFloat = active
                    ? CGFloat(6 + Int(min(1, level) * 7) - abs(idx - 2) * 2)
                    : CGFloat(3.5)
                RoundedRectangle(cornerRadius: 1)
                    .fill(active ? Color.green : Color.white.opacity(0.24))
                    .frame(width: 2, height: max(3, height))
                    .animation(.easeOut(duration: 0.1), value: level)
            }
        }
    }
}
