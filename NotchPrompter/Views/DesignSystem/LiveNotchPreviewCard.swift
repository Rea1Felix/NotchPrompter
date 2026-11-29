import NotchPrompterCore
import SwiftUI

/// Live WYSIWYG MacBook top-bezel simulator styled in the Obsidian Liquid-Glass hardware aesthetic,
/// responding in real time to `OverlayAppearanceConfig`, `ReadingContextSnapshot`, and notch geometry.
public struct LiveNotchPreviewCard: View {
    private let appearance: OverlayAppearanceConfig
    private let readingContext: ReadingContextSnapshot
    private let hotKeyLabel: String
    private let hasNotch: Bool
    private let isVoiceFollowing: Bool
    private let isPaused: Bool
    private let liveOverlayHeight: CGFloat?
    private let manualPhase: Double?

    public init(
        appearance: OverlayAppearanceConfig = OverlayAppearanceConfig(),
        readingContext: ReadingContextSnapshot,
        hotKeyLabel: String = "⌃⇧H",
        hasNotch: Bool = true,
        isVoiceFollowing: Bool,
        isPaused: Bool,
        liveOverlayHeight: CGFloat? = nil,
        manualPhase: Double? = nil
    ) {
        self.appearance = appearance
        self.readingContext = readingContext
        self.hotKeyLabel = hotKeyLabel
        self.hasNotch = hasNotch
        self.isVoiceFollowing = isVoiceFollowing
        self.isPaused = isPaused
        self.liveOverlayHeight = liveOverlayHeight
        self.manualPhase = manualPhase
    }

    private var effectiveGlow: Double {
        appearance.glow.effectiveMultiplier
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
        if effectiveGlow <= GlowConfiguration.offThreshold {
            return "發光關閉"
        }
        return "發光 \(Int((effectiveGlow * 100).rounded()))%"
    }

    private var fontRatio: CGFloat {
        let span = max(1.0, OverlaySizeLimits.maxFontSize - OverlaySizeLimits.minFontSize)
        return min(1.0, max(0.0, (appearance.fontSize - OverlaySizeLimits.minFontSize) / span))
    }

    private var scaledCurrentFontSize: CGFloat {
        6.6 + fontRatio * 8.8
    }

    private var scaledWingFontSize: CGFloat {
        max(5.0, min(scaledCurrentFontSize * 0.68, scaledCurrentFontSize - 1.2))
    }

    private func resolvedPreviewWidth(for viewportWidth: CGFloat) -> CGFloat {
        let span = max(1.0, OverlaySizeLimits.maxWidth - OverlaySizeLimits.minWidth)
        let widthRatio = min(1.0, max(0.0, (appearance.panelWidth - OverlaySizeLimits.minWidth) / span))
        let maxAllowed = max(196.0, viewportWidth - 24.0)
        let desired = 196.0 + widthRatio * max(0.0, maxAllowed - 196.0)
        return min(desired, maxAllowed)
    }

    private func safeViewportCeiling(for viewportHeight: CGFloat) -> CGFloat {
        max(52.0, viewportHeight - (hasNotch ? 20.0 : 32.0))
    }

    private func resolvedPreviewHeight(for viewportHeight: CGFloat) -> CGFloat {
        let span = max(1.0, OverlaySizeLimits.maxHeight - OverlaySizeLimits.minHeight)
        let heightRatio = min(1.0, max(0.0, (appearance.panelHeight - OverlaySizeLimits.minHeight) / span))
        let safeCeiling = safeViewportCeiling(for: viewportHeight)
        let minHeight = min(52.0, safeCeiling)
        let maxHeight = min(148.0, safeCeiling)
        return minHeight + heightRatio * max(0.0, maxHeight - minHeight)
    }

    private var formattedCounter: String {
        if readingContext.isEmpty {
            return "00 / 00"
        }
        let total = max(1, readingContext.totalCount)
        let current = min(max(1, readingContext.displayNumber), total)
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
                    .foregroundStyle(effectiveGlow <= GlowConfiguration.offThreshold ? Color.white.opacity(0.45) : statusAccent)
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
            let basePreviewHeight = resolvedPreviewHeight(for: proxy.size.height)
            let safeCeiling = safeViewportCeiling(for: proxy.size.height)
            let isAutoExpand = appearance.overflowMode == .autoExpandHeight
            let scale = previewWidth / max(1.0, appearance.panelWidth)
            let liveScaled = liveOverlayHeight.map { $0 * scale } ?? 0
            let expandFloor = min(safeCeiling, max(basePreviewHeight, liveScaled))
            let autoFitStageCeiling = max(22.0, basePreviewHeight - (hasNotch ? 25.0 : 29.0))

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
                    startRadius: 8,
                    endRadius: 240
                )

                // Subtle diagonal specular sweep + delicate horizon rules to demonstrate glass translucency
                studioGlassBackdrop

                // Subtle simulated macOS menu bar along top bezel
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Circle().fill(Color.white.opacity(0.32)).frame(width: 4.5, height: 4.5)
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.24)).frame(width: 15, height: 3)
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.18)).frame(width: 11, height: 3)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.20)).frame(width: 11, height: 3)
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.28)).frame(width: 19, height: 3)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 16)
                .background(Color.white.opacity(0.035))

                ZStack(alignment: .top) {
                    PrismaticGlowContainer(
                        shape: NotchFusedShape(
                            docked: hasNotch,
                            topShoulderRadius: 10,
                            bottomCornerRadius: 18,
                            floatingCornerRadius: 15
                        ),
                        fillColor: Color.black.opacity(appearance.backgroundOpacity),
                        glowIntensity: effectiveGlow,
                        isActive: effectiveGlow > GlowConfiguration.offThreshold,
                        manualPhase: manualPhase ?? (isActivelyFollowing ? nil : 0.08),
                        showTopSheen: true,
                        glowBleedPadding: 40
                    ) {
                        ClampedHeightLayout(
                            minHeight: isAutoExpand ? expandFloor : basePreviewHeight,
                            maxHeight: isAutoExpand ? safeCeiling : basePreviewHeight,
                            constrainChildHeight: !isAutoExpand
                        ) {
                            VStack(spacing: 2) {
                                topEarRow(previewWidth: previewWidth)
                                readingStage(
                                    previewWidth: previewWidth,
                                    maxStageHeight: isAutoExpand ? nil : autoFitStageCeiling
                                )
                            }
                        }
                        .frame(width: previewWidth)
                        .clipped()
                    }
                    .padding(.top, hasNotch ? 0 : 16)

                    if hasNotch {
                        hardwareCameraNotch
                            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
                    }
                }
                .animation(.easeOut(duration: 0.14), value: appearance)
                .animation(.spring(response: 0.30, dampingFraction: 0.85), value: hasNotch)
            }
        }
        .frame(minHeight: 136, maxHeight: .infinity)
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
            HStack(spacing: 3.5) {
                Circle()
                    .fill(statusAccent)
                    .frame(width: 5, height: 5)
                Text(statusLabel)
                    .font(.system(size: isCompact ? 7.5 : 8.5, weight: .semibold))
                    .foregroundStyle(statusAccent)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, hasNotch ? (isCompact ? 10 : 14) : 12)

            if hasNotch {
                Spacer()
                    .frame(width: 54)
            }

            HStack(spacing: 4) {
                Text(formattedCounter)
                    .font(ObsidianGlassFont.slashedZeroMono(size: isCompact ? 7.5 : 8.5, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.75))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if !hotKeyLabel.isEmpty && !isCompact {
                    Text(hotKeyLabel)
                        .font(ObsidianGlassFont.slashedZeroMono(size: 7.5, weight: .medium))
                        .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.78))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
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
            .padding(.trailing, hasNotch ? (isCompact ? 10 : 14) : 12)
        }
        .frame(height: 16)
        .padding(.top, hasNotch ? 0 : 4)
    }

    @ViewBuilder
    private func readingStage(previewWidth: CGFloat, maxStageHeight: CGFloat?) -> some View {
        let sidePadding: CGFloat = hasNotch ? 13 : 11
        let stageWidth = max(120, previewWidth - sidePadding * 2)
        let realStageWidth = max(180, appearance.panelWidth - 48.0)
        let showLeft = appearance.context.showPreviousContext
        let showRight = appearance.context.showNextContext
        let realLayout = OverlayColumnLayout.compute(
            stageWidth: realStageWidth,
            preferredCenterWidth: appearance.primaryColumnWidth,
            showPreviousContext: showLeft,
            showNextContext: showRight,
            dividerSlotWidth: 20.5
        )
        let dividerCount = (showLeft ? 1 : 0) + (showRight ? 1 : 0)
        let miniDividerSlot: CGFloat = 8.5
        let realContentSum = max(1.0, realStageWidth - CGFloat(dividerCount) * 20.5)
        let previewContentSum = max(90.0, stageWidth - CGFloat(dividerCount) * miniDividerSlot)
        let scaleRatio = previewContentSum / realContentSum

        let leadingEmptyW = realLayout.leadingEmptyWidth * scaleRatio
        let leftWingW = realLayout.leftWingWidth * scaleRatio
        let centerW = realLayout.centerWidth * scaleRatio
        let rightWingW = realLayout.rightWingWidth * scaleRatio
        let trailingEmptyW = realLayout.trailingEmptyWidth * scaleRatio
        let isAutoExpand = maxStageHeight == nil

        HStack(alignment: .top, spacing: 0) {
            if leadingEmptyW > 0.5 {
                Color.clear
                    .frame(width: leadingEmptyW, height: 1)
            }

            if showLeft {
                VStack(alignment: .leading, spacing: 1) {
                    Text("上一句")
                        .font(.system(size: 5.2, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.32))
                    Text(displayPreviousSentence)
                        .font(.system(size: scaledWingFontSize))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineLimit(3)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: leftWingW, alignment: .leading)

                miniHairline
                    .padding(.horizontal, 4)
            }

            Group {
                if isAutoExpand {
                    Text(displayCurrentSentence)
                        .font(.system(size: scaledCurrentFontSize, weight: .semibold))
                        .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.96))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: centerW, alignment: .top)
                } else {
                    Text(displayCurrentSentence)
                        .font(.system(size: scaledCurrentFontSize, weight: .semibold))
                        .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.96))
                        .multilineTextAlignment(.center)
                        .lineLimit(nil)
                        .minimumScaleFactor(0.55)
                        .allowsTightening(true)
                        .frame(width: centerW)
                        .frame(maxHeight: maxStageHeight, alignment: .top)
                }
            }

            if showRight {
                miniHairline
                    .padding(.horizontal, 4)

                VStack(alignment: .leading, spacing: 1) {
                    Text("下一句")
                        .font(.system(size: 5.2, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.32))
                    Text(displayNextSentence)
                        .font(.system(size: scaledWingFontSize))
                        .foregroundStyle(Color.white.opacity(0.48))
                        .lineLimit(3)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: rightWingW, alignment: .leading)
            }

            if trailingEmptyW > 0.5 {
                Color.clear
                    .frame(width: trailingEmptyW, height: 1)
            }
        }
        .frame(width: stageWidth, alignment: .top)
        .padding(.horizontal, sidePadding)
        .padding(.bottom, 7)
    }

    private var studioGlassBackdrop: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: Color(red: 0.44, green: 0.68, blue: 0.96).opacity(0.11), location: 0.36),
                    .init(color: Color.white.opacity(0.055), location: 0.50),
                    .init(color: Color(red: 0.38, green: 0.58, blue: 0.86).opacity(0.07), location: 0.66),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 24) {
                studioHorizonRule(opacity: 0.055)
                studioHorizonRule(opacity: 0.095)
                studioHorizonRule(opacity: 0.050)
            }
            .padding(.top, 36)
        }
        .allowsHitTesting(false)
    }

    private func studioHorizonRule(opacity: Double) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [.clear, Color.white.opacity(opacity), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(height: 0.5)
            .padding(.horizontal, 24)
    }

    private var miniHairline: some View {
        Rectangle()
            .fill(Color.white.opacity(0.11))
            .frame(width: 0.5, height: 22)
    }

    private var hardwareCameraNotch: some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 6,
                bottomTrailingRadius: 6,
                topTrailingRadius: 0,
                style: .continuous
            )
            .fill(Color.black)
            .frame(width: 50, height: 15)

            Circle()
                .fill(Color(red: 0.08, green: 0.09, blue: 0.11))
                .frame(width: 4.5, height: 4.5)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                )
        }
    }

    private var leftFooterMetrics: String {
        let w = Int(appearance.panelWidth.rounded())
        let h = Int(appearance.panelHeight.rounded())
        var sizePart = "視窗 \(w)×\(h)"
        if let liveOverlayHeight, Int(liveOverlayHeight.rounded()) > h + 2 {
            sizePart += "→\(Int(liveOverlayHeight.rounded()))"
        }
        var parts = [
            "字級 \(Int(appearance.fontSize.rounded())) pt",
            "主稿 \(Int(appearance.primaryColumnWidth.rounded())) px",
            sizePart
        ]
        let opacityPct = Int((appearance.backgroundOpacity * 100).rounded())
        if opacityPct < 100 {
            parts.append("透明 \(opacityPct)%")
        }
        return parts.joined(separator: " · ")
    }

    private var footerRow: some View {
        let heightModeLabel = appearance.overflowMode == .autoExpandHeight ? "自動高度" : "固定高度"
        return HStack(spacing: 4) {
            Text(leftFooterMetrics)
                .font(ObsidianGlassFont.slashedZeroMono(size: 9.5, weight: .medium))
                .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.62))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .allowsTightening(true)
            Spacer(minLength: 4)
            Text("\(heightModeLabel) · \(hasNotch ? "貼合瀏海" : "無瀏海懸浮")")
                .font(.system(size: 9.5))
                .foregroundStyle(Color.white.opacity(0.44))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private struct ClampedHeightLayout: Layout {
        let minHeight: CGFloat
        let maxHeight: CGFloat
        let constrainChildHeight: Bool

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let child = subviews.first else {
                return CGSize(width: proposal.width ?? 0, height: minHeight)
            }
            let targetProposal = ProposedViewSize(
                width: proposal.width,
                height: constrainChildHeight ? maxHeight : nil
            )
            let measured = child.sizeThatFits(targetProposal)
            let clampedH = min(maxHeight, max(minHeight, measured.height))
            return CGSize(width: proposal.width ?? measured.width, height: clampedH)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard let child = subviews.first else { return }
            let childProposal = ProposedViewSize(
                width: bounds.width,
                height: constrainChildHeight ? bounds.height : nil
            )
            child.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: childProposal)
        }
    }

    private var displayPreviousSentence: String {
        if readingContext.isEmpty {
            return "—"
        }
        let trimmed = readingContext.previousText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }

    private var displayCurrentSentence: String {
        if readingContext.isEmpty {
            return "請先輸入講稿內容"
        }
        if readingContext.isCompleted {
            return "稿件已讀完"
        }
        let trimmed = readingContext.currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "調整外觀設定時，預覽會即時同步變化。" : trimmed
    }

    private var displayNextSentence: String {
        if readingContext.isEmpty {
            return "下一句預告"
        }
        if readingContext.isCompleted {
            return ""
        }
        let trimmed = readingContext.nextText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "（最後一句）" : trimmed
    }
}
