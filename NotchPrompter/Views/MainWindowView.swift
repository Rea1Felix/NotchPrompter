import CoreGraphics
import NotchPrompterCore
import SwiftUI
import UniformTypeIdentifiers

private enum ScriptPaneMode: String, CaseIterable, Identifiable {
    case edit
    case preview

    var id: String { rawValue }

    var title: String {
        switch self {
        case .edit: return "編輯"
        case .preview: return "分句"
        }
    }
}

/// Obsidian Hardware & Liquid-Glass studio workspace featuring inline readiness controls,
/// live 3-column WYSIWYG notch preview, bespoke Liquid Glass parameter sliders,
/// and a sculpted bottom action dock with prominent progress reset.
public struct MainWindowView: View {
    @Bindable public var coordinator: TeleprompterCoordinator
    public let onRegisterOpenWindow: (@MainActor @escaping () -> Void) -> Void

    @Environment(\.openWindow) private var openWindow
    @State private var didPerformInitialPreflight = false
    @State private var scriptPaneMode: ScriptPaneMode = .edit
    @State private var isImporterPresented = false
    @State private var isDropTargeted = false
    @State private var isAdvancedExpanded = false

    private let obsidianGreen = Color(red: 0.28, green: 0.88, blue: 0.56)
    private let obsidianAmber = Color(red: 0.99, green: 0.72, blue: 0.36)
    private let obsidianRed = Color(red: 0.98, green: 0.40, blue: 0.42)

    public init(
        coordinator: TeleprompterCoordinator,
        onRegisterOpenWindow: @escaping (@MainActor @escaping () -> Void) -> Void
    ) {
        self.coordinator = coordinator
        self.onRegisterOpenWindow = onRegisterOpenWindow
    }

    public var body: some View {
        ZStack {
            ObsidianStageBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                unifiedTopBar
                headerBottomSeam

                VStack(spacing: 12) {
                    HStack(alignment: .top, spacing: 14) {
                        leftScriptWorkspace
                            .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)

                        rightPreviewAndAppearancePane
                            .frame(minWidth: 420, idealWidth: 448, maxWidth: 472)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    bottomActionDock
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 14)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1020, minHeight: 740)
        .onAppear {
            onRegisterOpenWindow {
                openWindow(id: "main")
            }
            if !didPerformInitialPreflight {
                didPerformInitialPreflight = true
                Task {
                    await coordinator.refreshPreflight()
                }
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [
                .plainText,
                UTType(filenameExtension: "md") ?? .plainText
            ],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                coordinator.importPlainText(from: url)
            }
        }
    }

    // MARK: - Unified Native Titlebar Header

    private var unifiedTopBar: some View {
        ZStack {
            // Centered machined Obsidian readiness console (Microphone | Model | Refresh)
            ObsidianHeaderConsole {
                microphoneHeaderSegment
                ObsidianHeaderDivider()
                speechModelHeaderSegment
                ObsidianHeaderDivider()
                ObsidianHeaderActionSegment(
                    horizontalPadding: 7,
                    helpText: "重新檢查麥克風與語音模型狀態"
                ) {
                    Task {
                        await coordinator.refreshPreflight()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.84))
                }
            }

            HStack(spacing: 10) {
                // Brand identity aligned directly alongside macOS traffic lights (x = 9..69)
                HStack(spacing: 8) {
                    ObsidianBrandEmblem(systemName: "sparkles", size: 22)

                    Text("語音提詞器")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.95))
                }

                Spacer(minLength: 12)

                // Right unified offline privacy & global hotkey telemetry console
                ObsidianHeaderConsole {
                    HStack(spacing: 4.5) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(obsidianGreen)
                        Text("裝置端離線")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(obsidianGreen.opacity(0.92))
                    }
                    .padding(.horizontal, 10)
                    .help("100% 裝置端離線辨識，音訊與講稿僅保留於記憶體，絕不寫入磁碟")

                    ObsidianHeaderDivider()

                    HStack(spacing: 4.5) {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.68))
                        Text(coordinator.hotKeyPreset.displayTitle)
                            .font(ObsidianGlassFont.slashedZeroMono(size: 10.5, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.90))
                    }
                    .padding(.horizontal, 10)
                    .help("全域快捷鍵：立即隱藏或恢復提詞窗（\(coordinator.hotKeyPreset.displayTitle)）")
                }
            }
            .padding(.leading, 82)
            .padding(.trailing, 20)
        }
        .frame(height: 36)
        .padding(.top, 1)
    }

    private var headerBottomSeam: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.black.opacity(0.75))
                .frame(height: 0.75)
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 0.5)
        }
    }

    @ViewBuilder
    private var microphoneHeaderSegment: some View {
        switch coordinator.preflight.microphone {
        case .authorized:
            headerLEDText(color: obsidianGreen, text: "麥克風就緒")

        case .notDetermined:
            ObsidianHeaderActionSegment(
                accentTint: obsidianAmber,
                horizontalPadding: 9,
                helpText: "點擊以請求系統麥克風存取權限"
            ) {
                Task {
                    await coordinator.requestMicrophonePermission()
                }
            } label: {
                HStack(spacing: 5) {
                    headerStatusLED(color: obsidianAmber)
                    Text("麥克風 · 點此授權")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(obsidianAmber)
                }
            }

        case .denied, .restricted:
            ObsidianHeaderActionSegment(
                accentTint: obsidianAmber,
                horizontalPadding: 9,
                helpText: "開啟 macOS 系統設定的麥克風隱私權限"
            ) {
                coordinator.openMicrophonePrivacySettings()
            } label: {
                HStack(spacing: 5) {
                    headerStatusLED(color: obsidianAmber)
                    Text("開啟系統設定")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(obsidianAmber)
                }
            }
        }
    }

    @ViewBuilder
    private var speechModelHeaderSegment: some View {
        switch coordinator.preflight.assetReadiness {
        case .checking:
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                Text("檢查模型…")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.78))
            }
            .padding(.horizontal, 10)

        case .ready(let localeID):
            HStack(spacing: 5) {
                headerStatusLED(color: obsidianGreen)
                Text("模型就緒")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.88))
                Text(localeID)
                    .font(ObsidianGlassFont.slashedZeroMono(size: 10, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.68))
            }
            .padding(.horizontal, 10)

        case .needsDownload(let localeID):
            ObsidianHeaderActionSegment(
                accentTint: obsidianAmber,
                horizontalPadding: 9,
                helpText: "下載 \(localeID) 裝置端離線語音辨識模型"
            ) {
                Task {
                    await coordinator.downloadSelectedLanguageModel()
                }
            } label: {
                HStack(spacing: 5) {
                    headerStatusLED(color: obsidianAmber)
                    Text("下載 \(localeID) 模型")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(obsidianAmber)
                }
            }

        case .downloading(_, let progress):
            let eff = coordinator.isDownloadingModel ? coordinator.downloadProgress : progress
            let pct = Int((min(max(eff, 0), 1) * 100).rounded())
            HStack(spacing: 6) {
                ObsidianGlassProgressBar(fraction: min(max(eff, 0), 1), height: 3)
                    .frame(width: 44)
                Text("下載 \(pct)%")
                    .font(ObsidianGlassFont.slashedZeroMono(size: 10, weight: .medium))
                    .foregroundStyle(obsidianAmber)
            }
            .padding(.horizontal, 10)

        case .unsupportedDevice, .unsupportedLanguage:
            headerLEDText(color: obsidianAmber, text: "僅支援手動提詞")

        case .failed:
            headerLEDText(color: obsidianRed, text: "模型檢查失敗")
        }
    }

    private func headerLEDText(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            headerStatusLED(color: color)
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.88))
        }
        .padding(.horizontal, 10)
    }

    private func headerStatusLED(color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 5.5, height: 5.5)
            .shadow(color: color.opacity(0.65), radius: 2.5)
    }

    // MARK: - Left Script Workspace

    private var leftScriptWorkspace: some View {
        ObsidianGlassCard(cornerRadius: 16, padding: 13) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ObsidianGlassSegmentedControl(
                        selection: $coordinator.selectedLanguage,
                        options: [.traditionalChineseTW, .englishUS]
                    ) { language in
                        language == .traditionalChineseTW ? "繁體中文" : "English"
                    }
                    .fixedSize()

                    ObsidianGlassSegmentedControl(
                        selection: $scriptPaneMode,
                        options: ScriptPaneMode.allCases
                    ) { $0.title }
                    .fixedSize()

                    Spacer(minLength: 4)

                    Menu {
                        ForEach(SampleScriptPreset.allCases) { preset in
                            Button(preset.title) {
                                coordinator.loadSampleScript(preset)
                            }
                        }
                        Divider()
                        Button("清空講稿", role: .destructive) {
                            coordinator.scriptText = ""
                        }
                    } label: {
                        ObsidianGlassMenuChrome(isCompact: true) {
                            HStack(spacing: 5) {
                                Label("範本", systemImage: "text.book.closed")
                                    .font(.system(size: 11.5, weight: .medium))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.65))
                            }
                        }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)

                    ObsidianGlassButton(
                        ".txt/.md 匯入",
                        systemImage: "doc.badge.plus",
                        role: .secondary,
                        isCompact: true
                    ) {
                        isImporterPresented = true
                    }
                }

                Group {
                    switch scriptPaneMode {
                    case .edit:
                        scriptTextEditorArea
                    case .preview:
                        sentencePreviewList
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                scriptFooterStrip
            }
        }
    }

    private var scriptTextEditorArea: some View {
        ObsidianRecessedWell(cornerRadius: 12, isHighlighted: isDropTargeted) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $coordinator.scriptText)
                    .font(.system(size: 13.5))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if coordinator.scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("請輸入或貼上純文字講稿，或將 .txt / .md 檔案拖曳至此（僅保留於記憶體，不寫入磁碟）…")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.white.opacity(0.32))
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onDrop(of: [.fileURL, .utf8PlainText, .plainText], isTargeted: $isDropTargeted) { providers in
            handleScriptDrop(providers)
        }
    }

    private var sentencePreviewList: some View {
        ObsidianRecessedWell(cornerRadius: 12) {
            ScrollView {
                LazyVStack(spacing: 6) {
                    if coordinator.sentences.isEmpty {
                        Text("尚無可分句內容，請切換回「編輯」輸入講稿文字。")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .padding(.vertical, 32)
                    } else {
                        ForEach(coordinator.sentences) { sentence in
                            let isCurrent = !coordinator.isCompleted && coordinator.currentIndex == sentence.index
                            Button {
                                coordinator.jumpToSentence(at: sentence.index)
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(String(format: "%02d", sentence.index + 1))
                                        .font(
                                            ObsidianGlassFont.slashedZeroMono(
                                                size: 11,
                                                weight: isCurrent ? .semibold : .medium
                                            )
                                        )
                                        .foregroundStyle(
                                            isCurrent
                                                ? ObsidianGlassPalette.emissiveIce
                                                : Color.white.opacity(0.42)
                                        )
                                        .padding(.top, 2)

                                    Text(sentence.text)
                                        .font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
                                        .foregroundStyle(
                                            isCurrent ? Color.white : Color.white.opacity(0.76)
                                        )
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(
                                            isCurrent
                                                ? LinearGradient(
                                                    colors: [
                                                        ObsidianGlassPalette.backlightHigh.opacity(0.32),
                                                        ObsidianGlassPalette.backlightLow.opacity(0.20)
                                                    ],
                                                    startPoint: .top,
                                                    endPoint: .bottom
                                                )
                                                : LinearGradient(
                                                    colors: [
                                                        ObsidianGlassPalette.housingBottom.opacity(0.60),
                                                        ObsidianGlassPalette.recessedBottom.opacity(0.60)
                                                    ],
                                                    startPoint: .top,
                                                    endPoint: .bottom
                                                )
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(
                                            isCurrent
                                                ? ObsidianGlassPalette.emissiveSilver.opacity(0.60)
                                                : ObsidianGlassPalette.innerBevel.opacity(0.55),
                                            lineWidth: isCurrent ? 0.9 : 0.75
                                        )
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var scriptFooterStrip: some View {
        let metrics = coordinator.scriptMetrics
        let durationLabel = metrics.estimatedSeconds == 0 ? "預估 0 秒" : "預估\(metrics.formattedDuration)"

        return HStack(spacing: 10) {
            Text("共 \(metrics.sentenceCount) 句 · \(metrics.characterCount + metrics.wordCount) 字詞 · \(durationLabel)")
                .font(ObsidianGlassFont.slashedZeroMono(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.62))

            Spacer()

            if coordinator.currentIndex > 0 || coordinator.isCompleted {
                ObsidianGlassButton("回到第 1 句", role: .secondary, isCompact: true) {
                    coordinator.resetToStart()
                }
            }
        }
    }

    // MARK: - Right Preview & Appearance Pane

    private var rightPreviewAndAppearancePane: some View {
        VStack(spacing: 8) {
            previewCardSection
            appearanceAndHotKeyCard
                .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var previewCardSection: some View {
        let previousSentence: String = {
            guard !coordinator.sentences.isEmpty else { return "" }
            if coordinator.isCompleted {
                return coordinator.sentences.last?.text ?? ""
            }
            let idx = min(max(0, coordinator.currentIndex), coordinator.sentences.count - 1)
            return idx > 0 ? coordinator.sentences[idx - 1].text : ""
        }()

        let currentSentence: String = {
            guard !coordinator.sentences.isEmpty else { return "請先輸入講稿內容" }
            if coordinator.isCompleted { return "稿件已讀完" }
            let idx = min(max(0, coordinator.currentIndex), coordinator.sentences.count - 1)
            return coordinator.sentences[idx].text
        }()

        let nextSentence: String = {
            guard !coordinator.sentences.isEmpty, !coordinator.isCompleted else { return "" }
            let idx = min(max(0, coordinator.currentIndex), coordinator.sentences.count - 1)
            if idx + 1 < coordinator.sentences.count {
                return coordinator.sentences[idx + 1].text
            }
            return "（最後一句）"
        }()

        return LiveNotchPreviewCard(
            previousSentence: previousSentence,
            currentSentence: currentSentence,
            nextSentence: nextSentence,
            currentSentenceNumber: coordinator.displaySentenceNumber,
            totalSentences: coordinator.sentences.count,
            fontSize: coordinator.fontSize,
            panelWidth: coordinator.panelWidth,
            panelHeight: coordinator.panelHeight,
            primaryColumnWidth: coordinator.primaryColumnWidth,
            glowLevel: coordinator.glowLevel,
            isGlowEnabled: coordinator.isGlowEnabled,
            showPreviousContext: coordinator.showPreviousContext,
            showNextContext: coordinator.showNextContext,
            hotKeyLabel: coordinator.hotKeyPreset.displayTitle,
            hasNotch: coordinator.selectedScreenHasNotch,
            isVoiceFollowing: coordinator.isVoiceFollowing,
            isPaused: coordinator.isPaused
        )
    }

    private var appearanceAndHotKeyCard: some View {
        let fontSizeBinding = Binding<Double>(
            get: { Double(coordinator.fontSize) },
            set: { coordinator.fontSize = CGFloat($0.rounded()) }
        )
        let primaryColumnWidthBinding = Binding<Double>(
            get: { Double(coordinator.primaryColumnWidth) },
            set: { coordinator.primaryColumnWidth = CGFloat(($0 / 10.0).rounded() * 10.0) }
        )
        let panelWidthBinding = Binding<Double>(
            get: { Double(coordinator.panelWidth) },
            set: { coordinator.panelWidth = CGFloat(($0 / 10.0).rounded() * 10.0) }
        )
        let panelHeightBinding = Binding<Double>(
            get: { Double(coordinator.panelHeight) },
            set: { coordinator.panelHeight = CGFloat(($0 / 4.0).rounded() * 4.0) }
        )
        let glowBinding = Binding<Double>(
            get: { coordinator.isGlowEnabled ? coordinator.glowLevel * 100.0 : 0.0 },
            set: { newPercent in
                let normalized = min(1.0, max(0.0, newPercent / 100.0))
                if normalized <= 0.005 {
                    coordinator.isGlowEnabled = false
                    coordinator.glowLevel = 0.0
                } else {
                    coordinator.isGlowEnabled = true
                    coordinator.glowLevel = normalized
                }
            }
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
                        valueText: "\(Int(coordinator.fontSize)) pt"
                    ) {
                        LiquidGlassParameterSlider(
                            value: fontSizeBinding,
                            in: 16...36,
                            step: 1,
                            kind: .fontSize,
                            accessibilityLabel: "字體大小",
                            valueFormatter: { "\(Int($0.rounded())) pt" }
                        )
                    }
                    .zIndex(1)

                    sliderRow(
                        label: "主稿寬度",
                        valueText: "\(Int(coordinator.primaryColumnWidth)) px"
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
                        valueText: "\(Int(coordinator.panelWidth)) px"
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
                        valueText: "\(Int(coordinator.panelHeight)) px"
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
                            title: coordinator.isGlowEnabled ? "開啟" : "關閉",
                            isOn: $coordinator.isGlowEnabled,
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
                        isOn: $coordinator.showPreviousContext
                    )
                    ObsidianGlassTogglePill(
                        title: "右側：下一段",
                        isOn: $coordinator.showNextContext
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
                            ObsidianGlassMenuChrome(isCompact: true) {
                                HStack(spacing: 6) {
                                    Text(selectedScreenName)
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
                            ObsidianGlassMenuChrome(isCompact: true) {
                                HStack(spacing: 6) {
                                    Text(coordinator.hotKeyPreset.pickerLabel)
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

    // MARK: - Context-Aware Bottom Action Dock

    private var bottomActionDock: some View {
        let isActivelyListening = coordinator.isVoiceFollowing && !coordinator.isPaused
        let canResetProgress = !coordinator.sentences.isEmpty
            && (coordinator.currentIndex > 0 || coordinator.isCompleted)

        return ObsidianGlassCard(cornerRadius: 16, padding: 11) {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(statusIndicatorColor)
                        .frame(width: 7, height: 7)

                    Text(coordinator.statusMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 9) {
                    ObsidianGlassButton(
                        "重置進度",
                        systemImage: "arrow.counterclockwise",
                        role: .secondary,
                        isDisabled: !canResetProgress
                    ) {
                        coordinator.resetToStart()
                    }

                    if !coordinator.isSessionActive {
                        ObsidianGlassButton(
                            "手動提詞",
                            role: .secondary,
                            isDisabled: coordinator.sentences.isEmpty
                        ) {
                            coordinator.startManualPrompter()
                        }

                        GlowingAIActionButton(
                            title: "開始語音跟讀",
                            isActive: !coordinator.sentences.isEmpty,
                            isLoading: coordinator.isStartingVoice,
                            isDisabled: coordinator.sentences.isEmpty || coordinator.isStartingVoice || coordinator.isDownloadingModel,
                            glowIntensity: coordinator.effectiveGlowMultiplier
                        ) {
                            Task {
                                await coordinator.startVoicePrompter()
                            }
                        }
                        .padding(.leading, 3)
                    } else {
                        ObsidianGlassButton(
                            coordinator.isOverlayVisible ? "隱藏" : "顯示",
                            role: .secondary
                        ) {
                            coordinator.toggleOverlayVisibilityFromMainWindow()
                        }

                        ObsidianGlassButton(
                            "停止",
                            role: .destructive
                        ) {
                            coordinator.stopSession()
                        }

                        GlowingAIActionButton(
                            title: isActivelyListening ? "暫停跟讀" : "繼續語音跟讀",
                            isActive: !coordinator.sentences.isEmpty,
                            isLoading: coordinator.isStartingVoice,
                            isDisabled: coordinator.sentences.isEmpty || coordinator.isStartingVoice || coordinator.isDownloadingModel,
                            glowIntensity: coordinator.effectiveGlowMultiplier
                        ) {
                            if isActivelyListening {
                                coordinator.pauseVoiceFollow()
                            } else {
                                coordinator.resumeVoiceFollow()
                            }
                        }
                        .padding(.leading, 3)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var statusIndicatorColor: Color {
        if coordinator.isVoiceFollowing && !coordinator.isPaused {
            return obsidianGreen
        }
        if coordinator.isManualOnlyMode && !coordinator.isPaused {
            return ObsidianGlassPalette.emissiveIce
        }
        if coordinator.isPaused {
            return obsidianAmber
        }
        return Color.white.opacity(0.42)
    }

    // MARK: - Helpers

    private func handleScriptDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                    guard let data,
                          let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                    Task { @MainActor in
                        coordinator.importPlainText(from: url)
                    }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier) { data, _ in
                    guard let data,
                          let text = String(data: data, encoding: .utf8) else { return }
                    Task { @MainActor in
                        coordinator.scriptText = text
                    }
                }
                return true
            }
        }
        return false
    }
}
