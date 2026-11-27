import NotchPrompterCore
import SwiftUI

/// Live WYSIWYG MacBook top-bezel simulator styled in the Obsidian Liquid-Glass hardware aesthetic,
/// responding in real time to font size, panel width & height, 3-column wings, glow level, and notch geometry.
public struct LiveNotchPreviewCard: View {
    private let previousSentence: String
    private let currentSentence: String
    private let nextSentence: String
    private let currentSentenceNumber: Int
    private let totalSentences: Int
    private let fontSize: CGFloat
    private let panelWidth: CGFloat
    private let panelHeight: CGFloat
    private let primaryColumnWidth: CGFloat
    private let glowLevel: Double
    private let isGlowEnabled: Bool
    private let showPreviousContext: Bool
    private let showNextContext: Bool
    private let hotKeyLabel: String
    private let hasNotch: Bool
    private let isVoiceFollowing: Bool
    private let isPaused: Bool
    private let manualPhase: Double?

    public init(
        previousSentence: String = "",
        currentSentence: String,
        nextSentence: String,
        currentSentenceNumber: Int = 1,
        totalSentences: Int = 6,
        fontSize: CGFloat,
        panelWidth: CGFloat,
        panelHeight: CGFloat = OverlaySizeLimits.defaultHeight,
        primaryColumnWidth: CGFloat = OverlaySizeLimits.defaultPrimaryColumnWidth,
        glowLevel: Double = 0.45,
        isGlowEnabled: Bool = true,
        glowIntensity: GlowIntensityPreset? = nil,
        showPreviousContext: Bool = true,
        showNextContext: Bool = true,
        hotKeyLabel: String = "⌃⇧H",
        hasNotch: Bool = true,
        isVoiceFollowing: Bool,
        isPaused: Bool,
        manualPhase: Double? = nil
    ) {
        self.previousSentence = previousSentence
        self.currentSentence = currentSentence
        self.nextSentence = nextSentence
        self.currentSentenceNumber = currentSentenceNumber
        self.totalSentences = totalSentences
        self.fontSize = fontSize
        self.panelWidth = panelWidth
        self.panelHeight = panelHeight
        self.primaryColumnWidth = primaryColumnWidth
        if let glowIntensity {
            self.glowLevel = glowIntensity.multiplier
            self.isGlowEnabled = glowIntensity != .off
        } else {
            self.glowLevel = min(1.0, max(0.0, glowLevel))
            self.isGlowEnabled = isGlowEnabled
        }
        self.showPreviousContext = showPreviousContext
        self.showNextContext = showNextContext
        self.hotKeyLabel = hotKeyLabel
        self.hasNotch = hasNotch
        self.isVoiceFollowing = isVoiceFollowing
        self.isPaused = isPaused
        self.manualPhase = manualPhase
    }

    private var effectiveGlow: Double {
        isGlowEnabled ? glowLevel : 0.0
    }

    private var isActivelyFollowing: Bool {
        isVoiceFollowing && !isPaused
    }

    private var statusAccent: Color {
        if isActivelyFollowing {
            return Color(red: 0.24, green: 0.88, blue: 0.58)
        }
        if isPaused {
            return Color(red: 0.98, green: 0.66, blue: 0.26)
        }
        return ObsidianGlassPalette.emissiveSilver
    }

    private var statusLabel: String {
        if isActivelyFollowing { return "跟讀中" }
        if isPaused { return "已暫停" }
        return "預覽"
    }

    private var glowStatusText: String {
        if effectiveGlow <= 0.005 {
            return "發光關閉"
        }
        return "發光 \(Int((effectiveGlow * 100).rounded()))%"
    }

    private var fontRatio: CGFloat {
        min(1.0, max(0.0, (fontSize - 16.0) / 20.0))
    }

    private var scaledCurrentFontSize: CGFloat {
        7.8 + fontRatio * 6.4
    }

    private var scaledWingFontSize: CGFloat {
        5.8 + fontRatio * 3.2
    }

    private func resolvedPreviewWidth(for viewportWidth: CGFloat) -> CGFloat {
        let span = max(1.0, OverlaySizeLimits.maxWidth - OverlaySizeLimits.minWidth)
        let widthRatio = min(1.0, max(0.0, (panelWidth - OverlaySizeLimits.minWidth) / span))
        let desired = 172.0 + widthRatio * 212.0
        let maxAllowed = max(172.0, viewportWidth - 20.0)
        return min(desired, maxAllowed)
    }

    private var resolvedPreviewHeight: CGFloat {
        let span = max(1.0, OverlaySizeLimits.maxHeight - OverlaySizeLimits.minHeight)
        let heightRatio = min(1.0, max(0.0, (panelHeight - OverlaySizeLimits.minHeight) / span))
        return 52.0 + heightRatio * 56.0
    }

    private var formattedCounter: String {
        let total = max(1, totalSentences)
        let current = min(max(1, currentSentenceNumber), total)
        return String(format: "%02d / %02d", current, total)
    }

    public var body: some View {
        ObsidianGlassCard(cornerRadius: 16, padding: 10) {
            VStack(alignment: .leading, spacing: 7) {
                headerRow
                macBookViewport
                footerRow
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusAccent)
                    .frame(width: 6, height: 6)
                Text("即時外觀預覽")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.94))
            }

            Spacer()

            HStack(spacing: 5) {
                Text(hasNotch ? "瀏海貼合" : "外接懸浮")
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.88))
                Text("·")
                    .foregroundStyle(Color.white.opacity(0.28))
                Text(glowStatusText)
                    .foregroundStyle(effectiveGlow <= 0.005 ? Color.white.opacity(0.45) : statusAccent)
            }
            .font(ObsidianGlassFont.slashedZeroMono(size: 10.5, weight: .medium))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.067, green: 0.075, blue: 0.078),
                                Color(red: 0.050, green: 0.055, blue: 0.063)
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
                                ObsidianGlassPalette.topSpecularHairline.opacity(0.85),
                                ObsidianGlassPalette.bottomLip.opacity(0.5)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
        }
    }

    private var macBookViewport: some View {
        GeometryReader { proxy in
            let previewWidth = resolvedPreviewWidth(for: proxy.size.width)
            let previewHeight = resolvedPreviewHeight

            ZStack(alignment: .top) {
                // Obsidian Studio Stage (#05070A -> #0B1018 -> #06080C) + cool slate-blue horizon
                LinearGradient(
                    colors: [
                        Color(red: 0.020, green: 0.027, blue: 0.039),
                        Color(red: 0.043, green: 0.063, blue: 0.094),
                        Color(red: 0.024, green: 0.031, blue: 0.047)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                RadialGradient(
                    colors: [
                        ObsidianGlassPalette.backlightHigh.opacity(0.24),
                        ObsidianGlassPalette.backlightLow.opacity(0.10),
                        Color.clear
                    ],
                    center: .bottom,
                    startRadius: 6,
                    endRadius: 170
                )

                // Subtle simulated macOS menu bar along top bezel
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Circle().fill(Color.white.opacity(0.32)).frame(width: 4, height: 4)
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.24)).frame(width: 14, height: 3)
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.18)).frame(width: 10, height: 3)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.20)).frame(width: 10, height: 3)
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.28)).frame(width: 18, height: 3)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 15)
                .background(Color.white.opacity(0.035))

                ZStack(alignment: .top) {
                    PrismaticGlowContainer(
                        shape: NotchFusedShape(
                            docked: hasNotch,
                            topShoulderRadius: 9,
                            bottomCornerRadius: 16,
                            floatingCornerRadius: 14
                        ),
                        fillColor: .black,
                        glowIntensity: effectiveGlow,
                        isActive: effectiveGlow > 0.005,
                        manualPhase: manualPhase ?? (isActivelyFollowing ? nil : 0.08),
                        showTopSheen: true,
                        glowBleedPadding: 40
                    ) {
                        VStack(spacing: 4) {
                            topEarRow(previewWidth: previewWidth)
                            readingStage(previewWidth: previewWidth)
                                .frame(maxHeight: .infinity)
                        }
                        .frame(width: previewWidth, height: previewHeight)
                    }
                    .padding(.top, hasNotch ? 0 : 14)

                    if hasNotch {
                        hardwareCameraNotch
                            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
                    }
                }
                .animation(.easeOut(duration: 0.14), value: fontSize)
                .animation(.easeOut(duration: 0.14), value: panelWidth)
                .animation(.easeOut(duration: 0.14), value: panelHeight)
                .animation(.easeOut(duration: 0.14), value: primaryColumnWidth)
                .animation(.easeOut(duration: 0.14), value: showPreviousContext)
                .animation(.easeOut(duration: 0.14), value: showNextContext)
                .animation(.spring(response: 0.30, dampingFraction: 0.85), value: hasNotch)
            }
        }
        .frame(height: 128)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.75),
                            ObsidianGlassPalette.bottomLip.opacity(0.85)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
    }

    private func topEarRow(previewWidth: CGFloat) -> some View {
        let isCompact = previewWidth < 210
        return HStack(spacing: 0) {
            HStack(spacing: 3) {
                Circle()
                    .fill(statusAccent)
                    .frame(width: 4.5, height: 4.5)
                Text(statusLabel)
                    .font(.system(size: isCompact ? 7.0 : 8.0, weight: .semibold))
                    .foregroundStyle(statusAccent)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, hasNotch ? (isCompact ? 9 : 13) : 11)

            if hasNotch {
                Spacer()
                    .frame(width: 48)
            }

            HStack(spacing: 3) {
                Text(formattedCounter)
                    .font(ObsidianGlassFont.slashedZeroMono(size: isCompact ? 7.0 : 8.0, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.75))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if !hotKeyLabel.isEmpty && !isCompact {
                    Text(hotKeyLabel)
                        .font(ObsidianGlassFont.slashedZeroMono(size: 7.0, weight: .medium))
                        .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.78))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color(red: 0.08, green: 0.09, blue: 0.10))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, hasNotch ? (isCompact ? 9 : 13) : 11)
        }
        .frame(height: 14)
        .padding(.top, hasNotch ? 0 : 4)
    }

    @ViewBuilder
    private func readingStage(previewWidth: CGFloat) -> some View {
        let sidePadding: CGFloat = hasNotch ? 13 : 11
        let stageWidth = max(120, previewWidth - sidePadding * 2)
        let realStageWidth = max(180, panelWidth - 48.0)
        let realLayout = OverlayColumnLayout.compute(
            stageWidth: realStageWidth,
            preferredCenterWidth: primaryColumnWidth,
            showPreviousContext: showPreviousContext,
            showNextContext: showNextContext,
            dividerSlotWidth: 20.5
        )
        let dividerCount = (showPreviousContext ? 1 : 0) + (showNextContext ? 1 : 0)
        let miniDividerSlot: CGFloat = 8.5
        let realContentSum = max(1.0, realStageWidth - CGFloat(dividerCount) * 20.5)
        let previewContentSum = max(90.0, stageWidth - CGFloat(dividerCount) * miniDividerSlot)
        let scaleRatio = previewContentSum / realContentSum

        let leadingEmptyW = realLayout.leadingEmptyWidth * scaleRatio
        let leftWingW = realLayout.leftWingWidth * scaleRatio
        let centerW = realLayout.centerWidth * scaleRatio
        let rightWingW = realLayout.rightWingWidth * scaleRatio
        let trailingEmptyW = realLayout.trailingEmptyWidth * scaleRatio

        HStack(alignment: .center, spacing: 0) {
            if leadingEmptyW > 0.5 {
                Color.clear
                    .frame(width: leadingEmptyW, height: 1)
            }

            if showPreviousContext {
                VStack(alignment: .leading, spacing: 1) {
                    Text("上一句")
                        .font(.system(size: 5.2, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.32))
                    Text(displayPreviousSentence)
                        .font(.system(size: scaledWingFontSize))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: leftWingW, alignment: .leading)

                miniHairline
                    .padding(.horizontal, 4)
            }

            Text(displayCurrentSentence)
                .font(.system(size: scaledCurrentFontSize, weight: .semibold))
                .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.96))
                .multilineTextAlignment(.center)
                .lineLimit(showPreviousContext || showNextContext ? 2 : 3)
                .frame(width: centerW, alignment: .center)

            if showNextContext {
                miniHairline
                    .padding(.horizontal, 4)

                VStack(alignment: .leading, spacing: 1) {
                    Text("下一句")
                        .font(.system(size: 5.2, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.32))
                    Text(displayNextSentence)
                        .font(.system(size: scaledWingFontSize))
                        .foregroundStyle(Color.white.opacity(0.48))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: rightWingW, alignment: .leading)
            }

            if trailingEmptyW > 0.5 {
                Color.clear
                    .frame(width: trailingEmptyW, height: 1)
            }
        }
        .frame(width: stageWidth)
        .padding(.horizontal, sidePadding)
        .padding(.bottom, 7)
    }

    private var miniHairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.11))
            .frame(width: 0.5, height: 18)
    }

    private var hardwareCameraNotch: some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 5,
                bottomTrailingRadius: 5,
                topTrailingRadius: 0,
                style: .continuous
            )
            .fill(Color.black)
            .frame(width: 44, height: 14)

            Circle()
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
                .frame(width: 4, height: 4)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                )
        }
    }

    private var footerRow: some View {
        HStack {
            Text("字級 \(Int(fontSize)) pt · 主稿 \(Int(primaryColumnWidth)) px · 視窗 \(Int(panelWidth))×\(Int(panelHeight))")
                .font(ObsidianGlassFont.slashedZeroMono(size: 10.0, weight: .medium))
                .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.62))
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(hasNotch ? "貼合瀏海" : "無瀏海懸浮")
                .font(.system(size: 10.0))
                .foregroundStyle(Color.white.opacity(0.44))
                .lineLimit(1)
        }
    }

    private var displayPreviousSentence: String {
        let trimmed = previousSentence.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }

    private var displayCurrentSentence: String {
        let trimmed = currentSentence.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "調整外觀設定時，預覽會即時同步變化。" : trimmed
    }

    private var displayNextSentence: String {
        let trimmed = nextSentence.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return currentSentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "下一句預告"
            : "（最後一句）"
    }
}
