import CoreGraphics
import Foundation
import NotchPrompterCore
import Observation
import SwiftUI

/// Built-in sample scripts matching deliverable verification scenarios.
public enum SampleScriptPreset: String, CaseIterable, Identifiable, Sendable {
    case traditionalChinese
    case english
    case mixedTerms

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .traditionalChinese:
            return "繁中測試稿"
        case .english:
            return "英文測試稿"
        case .mixedTerms:
            return "中英夾雜測試稿"
        }
    }

    public var language: RecognitionLanguage {
        switch self {
        case .traditionalChinese, .mixedTerms:
            return .traditionalChineseTW
        case .english:
            return .englishUS
        }
    }

    public var text: String {
        switch self {
        case .traditionalChinese:
            return """
            大家好，今天要分享的是即時語音提詞器的設計與實作。
            這套工具會在螢幕瀏海下方顯示目前的講稿，幫助演講者維持自然的視線。
            透過裝置端的語音辨識引擎，系統能夠即時追蹤目前朗讀到哪一句。
            如果演講中途臨時需要補充幾句說明，提詞器也會保持穩定不亂跳。
            當你需要分享整個桌面畫面時，只要按下快捷鍵就能立刻隱藏提詞視窗。
            感謝大家的聆聽，接下來我們進入實際的系統展示環節。
            """
        case .english:
            return """
            Hello everyone, today we are introducing a notch teleprompter built natively for macOS.
            The floating window stays right beneath the camera notch so you can maintain natural eye contact.
            Using on-device speech recognition, the script advances smoothly as you finish each sentence.
            All audio buffers and transcripts remain strictly in memory and are never written to disk.
            Before sharing your entire desktop in a meeting, press the global shortcut to hide the overlay immediately.
            Thank you for your attention, and let us walk through a live demonstration now.
            """
        case .mixedTerms:
            return """
            今天我們要展示如何用 SwiftUI 打造低干擾的桌面提詞器介面。
            底層採用 Apple 的 SpeechAnalyzer 在裝置端進行即時語音對齊。
            為了降低整體 Latency，我們在音訊串流與句尾判斷之間做了細緻的緩衝控制。
            無論是在 Zoom 會議簡報，或是使用 WebRTC 進行線上直播，視線都能自然對準鏡頭。
            當畫面需要切換到全螢幕簡報時，全域快捷鍵可以立即把提詞視窗隱藏起來。
            以上是這次技術架構的重點分享，歡迎大家提出問題一起討論。
            """
        }
    }
}

/// Central @MainActor coordinator driving script segmentation, speech preflight,
/// on-device ASR matching, fused notch panel visibility, prismatic glow state, and global hotkeys.
@MainActor
@Observable
public final class TeleprompterCoordinator {
    public var scriptText: String {
        didSet {
            guard scriptText != oldValue else { return }
            handleScriptTextChanged()
        }
    }

    public var selectedLanguage: RecognitionLanguage {
        didSet {
            guard selectedLanguage != oldValue else { return }
            Task { [weak self] in
                await self?.refreshPreflight()
            }
        }
    }

    public var preflight: PreflightSnapshot = PreflightSnapshot()

    public private(set) var isSessionActive: Bool = false
    public private(set) var isOverlayVisible: Bool = false
    public private(set) var isVoiceFollowing: Bool = false
    public private(set) var isPaused: Bool = false
    public private(set) var isManualOnlyMode: Bool = false
    public private(set) var isOverlayHovered: Bool = false

    public private(set) var dockMode: NotchDockMode = .dockedToNotch
    public private(set) var notchMetrics: NotchMetrics = .none
    public private(set) var overlayBleedInsets: GlowBleedInsets = .zero
    public private(set) var sentencePulseCounter: Int = 0

    public private(set) var sentences: [ScriptSentence] = []
    public private(set) var currentIndex: Int = 0
    public private(set) var isCompleted: Bool = false

    public var fontSize: CGFloat = 22 {
        didSet {
            let clamped = min(max(fontSize, 16), 36)
            if clamped != fontSize {
                fontSize = clamped
                return
            }
            if fontSize != oldValue {
                refreshOverlayLayoutIfVisible()
            }
        }
    }

    public var panelWidth: CGFloat = OverlaySizeLimits.defaultWidth {
        didSet {
            let clamped = min(max(panelWidth, OverlaySizeLimits.minWidth), OverlaySizeLimits.maxWidth)
            if clamped != panelWidth {
                panelWidth = clamped
                return
            }
            if panelWidth != oldValue {
                refreshOverlayLayoutIfVisible()
            }
        }
    }

    public var panelHeight: CGFloat = OverlaySizeLimits.defaultHeight {
        didSet {
            let clamped = min(max(panelHeight, OverlaySizeLimits.minHeight), OverlaySizeLimits.maxHeight)
            if clamped != panelHeight {
                panelHeight = clamped
                return
            }
            if panelHeight != oldValue {
                refreshOverlayLayoutIfVisible()
            }
        }
    }

    public var primaryColumnWidth: CGFloat = OverlaySizeLimits.defaultPrimaryColumnWidth {
        didSet {
            let clamped = min(
                max(primaryColumnWidth, OverlaySizeLimits.minPrimaryColumnWidth),
                OverlaySizeLimits.maxPrimaryColumnWidth
            )
            if clamped != primaryColumnWidth {
                primaryColumnWidth = clamped
                return
            }
            if primaryColumnWidth != oldValue {
                refreshOverlayLayoutIfVisible()
            }
        }
    }

    public var showPreviousContext: Bool = true {
        didSet {
            guard showPreviousContext != oldValue else { return }
            refreshOverlayLayoutIfVisible()
        }
    }

    public var showNextContext: Bool = true {
        didSet {
            guard showNextContext != oldValue else { return }
            refreshOverlayLayoutIfVisible()
        }
    }

    public var glowLevel: Double = 0.45 {
        didSet {
            guard !isSyncingGlowState else { return }
            isSyncingGlowState = true
            defer { isSyncingGlowState = false }

            let clamped = min(max(glowLevel, 0.0), 1.0)
            if clamped <= 0.005 {
                glowLevel = 0.0
                isGlowEnabled = false
                glowIntensity = .off
            } else {
                glowLevel = clamped
                isGlowEnabled = true
                lastNonZeroGlowLevel = clamped
                glowIntensity = Self.legacyPreset(for: clamped)
            }
            refreshOverlayLayoutIfVisible()
        }
    }

    public var isGlowEnabled: Bool = true {
        didSet {
            guard !isSyncingGlowState, isGlowEnabled != oldValue else { return }
            isSyncingGlowState = true
            defer { isSyncingGlowState = false }

            if isGlowEnabled {
                if glowLevel <= 0.005 {
                    glowLevel = lastNonZeroGlowLevel > 0.005 ? lastNonZeroGlowLevel : 0.45
                }
                glowIntensity = Self.legacyPreset(for: glowLevel)
            } else {
                if glowLevel > 0.005 {
                    lastNonZeroGlowLevel = glowLevel
                }
                glowIntensity = .off
            }
            refreshOverlayLayoutIfVisible()
        }
    }

    public var effectiveGlowMultiplier: Double {
        isGlowEnabled ? glowLevel : 0.0
    }

    public var glowIntensity: GlowIntensityPreset = .standard {
        didSet {
            guard !isSyncingGlowState, glowIntensity != oldValue else { return }
            isSyncingGlowState = true
            defer { isSyncingGlowState = false }

            switch glowIntensity {
            case .off:
                if glowLevel > 0.005 {
                    lastNonZeroGlowLevel = glowLevel
                }
                isGlowEnabled = false
                glowLevel = 0.0
            case .subtle:
                isGlowEnabled = true
                glowLevel = 0.30
                lastNonZeroGlowLevel = 0.30
            case .standard:
                isGlowEnabled = true
                glowLevel = 0.45
                lastNonZeroGlowLevel = 0.45
            case .vivid:
                isGlowEnabled = true
                glowLevel = 0.85
                lastNonZeroGlowLevel = 0.85
            }
            refreshOverlayLayoutIfVisible()
        }
    }

    public var selectedScreenID: CGDirectDisplayID? = nil {
        didSet {
            guard selectedScreenID != oldValue else { return }
            panelController.setSelectedScreen(displayID: selectedScreenID)
            refreshOverlayLayoutIfVisible()
        }
    }

    public private(set) var availableScreens: [ScreenDescriptor] = []

    public var hotKeyPreset: HideHotKeyPreset = .controlShiftH {
        didSet {
            guard hotKeyPreset != oldValue else { return }
            applyHotKeyPreset(hotKeyPreset)
        }
    }

    public var excludeFromCaptureAuxiliary: Bool = false {
        didSet {
            panelController.excludeFromCapture = excludeFromCaptureAuxiliary
        }
    }

    public private(set) var statusMessage: String = "尚未開始提詞，請先確認麥克風與語言模型狀態。"
    public private(set) var hotKeyStatusMessage: String = ""
    public private(set) var hotKeyRegistered: Bool = false
    public private(set) var audioLevel: Float = 0
    public private(set) var engineState: SpeechEngineState = .idle
    public private(set) var isDownloadingModel: Bool = false
    public private(set) var downloadProgress: Double = 0
    public private(set) var isStartingVoice: Bool = false

    public var scriptMetrics: ScriptMetrics {
        ScriptMetrics.compute(from: sentences, language: selectedLanguage)
    }

    public var selectedScreenHasNotch: Bool {
        if let selectedScreenID,
           let matched = availableScreens.first(where: { $0.id == selectedScreenID }) {
            return matched.hasNotch
        }
        if selectedScreenID == nil {
            if availableScreens.contains(where: { $0.isBuiltIn && $0.hasNotch }) {
                return true
            }
            if !availableScreens.isEmpty {
                return false
            }
        }
        return panelController.isScreenNotched(displayID: selectedScreenID)
    }

    public let panelController: PrompterPanelController
    public let hotKeyManager: GlobalHotKeyManager
    private let preflightService: SpeechPreflightService
    private let speechEngine: AppleSpeechEngine
    private let matcher: TeleprompterMatcher

    private var activeSpeechEpoch: Int = 0
    private var lastMeasuredOverlayHeight: CGFloat = OverlaySizeLimits.defaultHeight
    private var lastNonZeroGlowLevel: Double = 0.45
    private var isSyncingGlowState: Bool = false

    public init(
        panelController: PrompterPanelController? = nil,
        hotKeyManager: GlobalHotKeyManager? = nil,
        preflightService: SpeechPreflightService? = nil,
        speechEngine: AppleSpeechEngine? = nil
    ) {
        let defaultPreset = SampleScriptPreset.traditionalChinese
        let initialText = defaultPreset.text
        let initialSentences = ScriptSegmenter.segment(initialText)

        self.scriptText = initialText
        self.selectedLanguage = defaultPreset.language
        self.sentences = initialSentences

        let resolvedPanelController = panelController ?? PrompterPanelController()
        self.panelController = resolvedPanelController
        self.hotKeyManager = hotKeyManager ?? GlobalHotKeyManager()
        self.preflightService = preflightService ?? SpeechPreflightService()
        self.speechEngine = speechEngine ?? AppleSpeechEngine()
        self.matcher = TeleprompterMatcher(sentences: initialSentences)
        self.matcher.setLocked(true)
        self.activeSpeechEpoch = self.matcher.sessionEpoch

        self.availableScreens = resolvedPanelController.availableScreens()
        self.dockMode = resolvedPanelController.dockMode
        self.notchMetrics = resolvedPanelController.currentNotchMetrics
        self.overlayBleedInsets = resolvedPanelController.currentBleedInsets

        resolvedPanelController.onAvailableScreensChanged = { [weak self] in
            self?.availableScreens = self?.panelController.availableScreens() ?? []
        }
        resolvedPanelController.onDockStateChanged = { [weak self] mode, metrics, bleed in
            guard let self else { return }
            self.dockMode = mode
            self.notchMetrics = metrics
            self.overlayBleedInsets = bleed
        }
        resolvedPanelController.onHoverChanged = { [weak self] hovered in
            self?.isOverlayHovered = hovered
        }

        setupSpeechCallbacks()
        applyHotKeyPreset(self.hotKeyPreset)
    }

    // MARK: - Preflight & Permissions

    public func refreshPreflight() async {
        preflight.microphone = preflightService.currentMicrophoneStatus()
        preflight.assetReadiness = .checking
        let readiness = await preflightService.checkLanguageReadiness(for: selectedLanguage)
        preflight.assetReadiness = readiness
    }

    public func requestMicrophonePermission() async {
        let state = await preflightService.requestMicrophoneAccess()
        preflight.microphone = state
        switch state {
        case .authorized:
            statusMessage = "麥克風已授權，您可以開始語音跟讀提詞。"
        case .denied:
            statusMessage = "麥克風權限已拒絕，請前往系統設定開啟「麥克風」權限，或先使用手動提詞。"
        case .restricted:
            statusMessage = "麥克風受系統管理限制無法使用，您仍可使用手動提詞。"
        case .notDetermined:
            statusMessage = "尚未取得麥克風權限。"
        }
    }

    public func openMicrophonePrivacySettings() {
        preflightService.openMicrophonePrivacySettings()
    }

    public func downloadSelectedLanguageModel() async {
        guard !isDownloadingModel else { return }
        isDownloadingModel = true
        downloadProgress = 0
        preflight.assetReadiness = .downloading(
            resolvedLocaleID: selectedLanguage.rawValue,
            progress: 0
        )
        statusMessage = "正在下載 \(selectedLanguage.displayName) 離線語音模型…"

        let finalReadiness = await preflightService.downloadModel(for: selectedLanguage) { [weak self] progress in
            guard let self else { return }
            self.downloadProgress = progress
            self.preflight.assetReadiness = .downloading(
                resolvedLocaleID: self.selectedLanguage.rawValue,
                progress: progress
            )
        }

        isDownloadingModel = false
        preflight.assetReadiness = finalReadiness
        switch finalReadiness {
        case .ready:
            downloadProgress = 1.0
            statusMessage = "\(selectedLanguage.displayName) 離線語音模型已就緒。"
        case .needsDownload:
            statusMessage = "語言模型尚未完成安裝，請稍後再試或先使用手動提詞。"
        case .unsupportedDevice(let reason), .unsupportedLanguage(let reason), .failed(let reason):
            statusMessage = reason
        default:
            break
        }
    }

    // MARK: - Script & Display Configuration

    public func loadSampleScript(_ preset: SampleScriptPreset) {
        selectedLanguage = preset.language
        scriptText = preset.text
        statusMessage = "已載入「\(preset.title)」（共 \(sentences.count) 句）。"
    }

    public func importPlainText(from url: URL) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let loadedText = try String(contentsOf: url, encoding: .utf8)
            let trimmed = loadedText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                statusMessage = "匯入的檔案內容為空，已保留原有講稿。"
                return
            }
            scriptText = loadedText
            statusMessage = "已從檔案匯入講稿（共 \(sentences.count) 句，僅保留於記憶體中）。"
        } catch {
            statusMessage = "無法讀取 UTF-8 純文字講稿檔案（請確認格式為 .txt 或 .md）。"
        }
    }

    public func applyHotKeyPreset(_ preset: HideHotKeyPreset) {
        let result = hotKeyManager.register(preset: preset) { [weak self] in
            self?.toggleOverlayFromHotKey()
        }
        hotKeyRegistered = result.isRegistered
        hotKeyStatusMessage = result.statusMessage
    }

    public func increaseFontSize() {
        fontSize = min(fontSize + 2, 36)
    }

    public func decreaseFontSize() {
        fontSize = max(fontSize - 2, 16)
    }

    public func resetOverlayPosition() {
        panelController.resetToDefaultPosition()
        statusMessage = "已將提詞視窗移回瀏海下方預設位置。"
    }

    public func handleOverlayMeasuredHeight(_ height: CGFloat) {
        guard height.isFinite, height > 1 else { return }
        let targetHeight = max(panelHeight, height)
        guard abs(targetHeight - lastMeasuredOverlayHeight) > 0.5 else { return }
        lastMeasuredOverlayHeight = targetHeight
        panelController.updateSize(CGSize(width: panelWidth, height: targetHeight))
    }

    private static func legacyPreset(for level: Double) -> GlowIntensityPreset {
        if level <= 0.005 { return .off }
        if level <= 0.38 { return .subtle }
        if level <= 0.72 { return .standard }
        return .vivid
    }

    // MARK: - Prompter Lifecycle

    public func startVoicePrompter() async {
        await startVoicePrompterInternal(resetIfCompleted: true)
    }

    public func startManualPrompter() {
        guard !sentences.isEmpty else {
            statusMessage = "講稿內容為空，請先輸入至少一句講稿。"
            return
        }

        Task { [speechEngine] in
            await speechEngine.stop()
        }

        if isCompleted {
            matcher.resetToStart()
            currentIndex = matcher.currentIndex
            isCompleted = matcher.isCompleted
        }

        matcher.setLocked(true)
        activeSpeechEpoch = matcher.sessionEpoch
        isSessionActive = true
        isManualOnlyMode = true
        isVoiceFollowing = false
        isPaused = false
        isOverlayVisible = true
        audioLevel = 0

        showOverlay()
        statusMessage = "已啟動手動提詞模式（第 \(displaySentenceNumber) / \(sentences.count) 句）。"
    }

    public func toggleOverlayFromHotKey() {
        if isOverlayVisible {
            hideOverlayInternal(triggeredByHotKey: true)
        } else {
            showOverlayFromHotKey()
        }
    }

    public func hideOverlayFromHotKey() {
        hideOverlayInternal(triggeredByHotKey: true)
    }

    public func hideOverlay() {
        hideOverlayInternal(triggeredByHotKey: false)
    }

    public func showOverlayFromHotKey() {
        restoreOverlayPaused(triggeredByHotKey: true)
    }

    public func showOverlayFromMenuBar() {
        restoreOverlayPaused(triggeredByHotKey: false)
    }

    private func restoreOverlayPaused(triggeredByHotKey: Bool) {
        guard !sentences.isEmpty else {
            statusMessage = "講稿內容為空，請先開啟主視窗輸入講稿。"
            return
        }

        if !isSessionActive {
            isSessionActive = true
            isManualOnlyMode = false
        }

        // Restoring via hotkey or menu bar ALWAYS starts in paused + locked state so cursor never jumps unexpectedly.
        matcher.setLocked(true)
        activeSpeechEpoch = matcher.sessionEpoch
        isPaused = true
        isVoiceFollowing = false
        isOverlayVisible = true
        audioLevel = 0

        showOverlay()
        if triggeredByHotKey {
            statusMessage = "已透過快捷鍵恢復顯示提詞視窗（目前為暫停狀態，位於第 \(displaySentenceNumber) / \(sentences.count) 句）。"
        } else {
            statusMessage = "已恢復顯示提詞視窗（目前為暫停狀態，位於第 \(displaySentenceNumber) / \(sentences.count) 句）。"
        }
    }

    public func toggleOverlayVisibilityFromMainWindow() {
        if isOverlayVisible {
            hideOverlay()
        } else {
            showOverlayFromMenuBar()
        }
    }

    public func pauseVoiceFollow() {
        matcher.setLocked(true)
        activeSpeechEpoch = matcher.sessionEpoch
        isPaused = true
        isVoiceFollowing = false
        audioLevel = 0

        Task { [speechEngine] in
            await speechEngine.stop()
        }

        refreshOverlayLayoutIfVisible()
        statusMessage = "已暫停語音跟讀（第 \(displaySentenceNumber) / \(sentences.count) 句）。"
    }

    public func resumeVoiceFollow() {
        Task { [weak self] in
            await self?.startVoicePrompterInternal(resetIfCompleted: false)
        }
    }

    public func stepNext() {
        guard !sentences.isEmpty else { return }
        currentIndex = matcher.stepNext()
        isCompleted = matcher.isCompleted
        activeSpeechEpoch = matcher.sessionEpoch
        sentencePulseCounter += 1
        refreshOverlayLayoutIfVisible()
        updateStepStatusMessage()
    }

    public func stepPrevious() {
        guard !sentences.isEmpty else { return }
        currentIndex = matcher.stepPrevious()
        isCompleted = matcher.isCompleted
        activeSpeechEpoch = matcher.sessionEpoch
        sentencePulseCounter += 1
        refreshOverlayLayoutIfVisible()
        updateStepStatusMessage()
    }

    private func updateStepStatusMessage() {
        if isCompleted {
            statusMessage = "講稿已全部朗讀完成。"
        } else if isManualOnlyMode && !isPaused {
            statusMessage = "手動提詞中（第 \(displaySentenceNumber) / \(sentences.count) 句）。"
        } else if isVoiceFollowing && !isPaused {
            statusMessage = "語音跟讀中（\(selectedLanguage.displayName)｜第 \(displaySentenceNumber) / \(sentences.count) 句）"
        } else if isPaused {
            statusMessage = "已暫停於第 \(displaySentenceNumber) / \(sentences.count) 句。"
        } else {
            statusMessage = "已切換至第 \(displaySentenceNumber) / \(sentences.count) 句。"
        }
    }

    public func jumpToSentence(at index: Int) {
        guard !sentences.isEmpty else { return }
        currentIndex = matcher.jumpTo(index)
        isCompleted = matcher.isCompleted
        activeSpeechEpoch = matcher.sessionEpoch
        sentencePulseCounter += 1
        refreshOverlayLayoutIfVisible()
        statusMessage = "已跳至第 \(displaySentenceNumber) / \(sentences.count) 句。"
    }

    public func resetToStart() {
        matcher.resetToStart()
        currentIndex = matcher.currentIndex
        isCompleted = matcher.isCompleted
        activeSpeechEpoch = matcher.sessionEpoch
        sentencePulseCounter += 1
        refreshOverlayLayoutIfVisible()
        statusMessage = "已回到第 1 句。"
    }

    public func stopSession() {
        matcher.setLocked(true)
        isSessionActive = false
        isOverlayVisible = false
        isOverlayHovered = false
        isVoiceFollowing = false
        isPaused = false
        isManualOnlyMode = false
        audioLevel = 0
        panelController.hide()

        Task { [speechEngine] in
            await speechEngine.stop()
        }

        matcher.resetToStart()
        currentIndex = matcher.currentIndex
        isCompleted = matcher.isCompleted
        activeSpeechEpoch = matcher.sessionEpoch
        statusMessage = "已停止提詞。"
    }

    public func cleanupBeforeTermination() {
        matcher.setLocked(true)
        isOverlayHovered = false
        panelController.hide()
        hotKeyManager.unregister()
        Task { [speechEngine] in
            await speechEngine.stop()
        }
    }

    // MARK: - Computed Status Text

    public var displaySentenceNumber: Int {
        guard !sentences.isEmpty else { return 0 }
        return min(currentIndex + 1, sentences.count)
    }

    public var menuBarStatusSummary: String {
        guard !sentences.isEmpty else {
            return "待機中（尚未載入講稿）"
        }
        if !isSessionActive {
            return "待機中（共 \(sentences.count) 句）"
        }
        if !isOverlayVisible {
            return "已隱藏（暫停於第 \(displaySentenceNumber) / \(sentences.count) 句）"
        }
        if isCompleted {
            return "已完成朗讀（共 \(sentences.count) / \(sentences.count) 句）"
        }
        if isManualOnlyMode {
            return "手動提詞中（第 \(displaySentenceNumber) / \(sentences.count) 句）"
        }
        if isPaused {
            return "已暫停（第 \(displaySentenceNumber) / \(sentences.count) 句）"
        }
        if isVoiceFollowing {
            return "語音跟讀中（第 \(displaySentenceNumber) / \(sentences.count) 句）"
        }
        return "提詞準備中（第 \(displaySentenceNumber) / \(sentences.count) 句）"
    }

    // MARK: - Private Logic

    private func startVoicePrompterInternal(resetIfCompleted: Bool) async {
        guard !isStartingVoice else { return }
        guard !sentences.isEmpty else {
            statusMessage = "講稿內容為空，請先輸入至少一句講稿。"
            return
        }

        isStartingVoice = true
        defer { isStartingVoice = false }

        if preflightService.currentMicrophoneStatus() == .notDetermined {
            preflight.microphone = await preflightService.requestMicrophoneAccess()
        } else {
            preflight.microphone = preflightService.currentMicrophoneStatus()
        }

        guard preflight.microphone == .authorized else {
            switch preflight.microphone {
            case .denied:
                statusMessage = "尚未授權麥克風權限，請於系統設定開啟權限，或改用「手動提詞」。"
            case .restricted:
                statusMessage = "系統限制存取麥克風，無法啟用語音跟讀，請改用「手動提詞」。"
            case .notDetermined:
                statusMessage = "尚未取得麥克風權限，無法啟用語音跟讀。"
            case .authorized:
                break
            }
            return
        }

        let readiness = await preflightService.checkLanguageReadiness(for: selectedLanguage)
        preflight.assetReadiness = readiness

        guard case .ready = readiness else {
            switch readiness {
            case .needsDownload:
                statusMessage = "\(selectedLanguage.displayName) 離線語音模型尚未下載，請先點擊「下載語言模型」，或先使用「手動提詞」。"
            case .downloading:
                statusMessage = "語言模型仍在下載中，請稍候完成，或先使用「手動提詞」。"
            case .unsupportedDevice(let reason), .unsupportedLanguage(let reason), .failed(let reason):
                statusMessage = reason
            case .checking:
                statusMessage = "仍在檢查語音模型狀態，請稍候。"
            case .ready:
                break
            }
            return
        }

        if resetIfCompleted && isCompleted {
            matcher.resetToStart()
            currentIndex = matcher.currentIndex
            isCompleted = matcher.isCompleted
        }

        isSessionActive = true
        isManualOnlyMode = false
        isPaused = false
        isVoiceFollowing = true
        isOverlayVisible = true
        matcher.setLocked(false)
        let startEpoch = matcher.sessionEpoch
        activeSpeechEpoch = startEpoch

        showOverlay()
        statusMessage = "正在啟動裝置端語音跟讀…"

        let hints = extractContextualHints(from: sentences)
        do {
            try await speechEngine.start(language: selectedLanguage, contextualHints: hints)

            // Guard against hide/pause/stop occurring while SpeechAnalyzer was starting.
            if !isSessionActive || !isOverlayVisible || isPaused || !isVoiceFollowing || matcher.sessionEpoch != startEpoch {
                await speechEngine.stop()
                return
            }

            statusMessage = "語音跟讀中（\(selectedLanguage.displayName)｜第 \(displaySentenceNumber) / \(sentences.count) 句）"
        } catch {
            matcher.setLocked(true)
            activeSpeechEpoch = matcher.sessionEpoch
            isVoiceFollowing = false
            isPaused = true
            audioLevel = 0
            statusMessage = "無法啟動語音辨識：\(error.localizedDescription)（已維持暫停狀態，仍可手動操作）"
        }
    }

    private func hideOverlayInternal(triggeredByHotKey: Bool) {
        // Lock matcher synchronously first so in-flight callbacks from before hide cannot advance cursor.
        matcher.setLocked(true)
        activeSpeechEpoch = matcher.sessionEpoch
        isOverlayVisible = false
        isOverlayHovered = false
        isPaused = true
        isVoiceFollowing = false
        audioLevel = 0

        panelController.hide()

        Task { [speechEngine] in
            await speechEngine.stop()
        }

        if sentences.isEmpty {
            statusMessage = "已隱藏提詞視窗。"
        } else if triggeredByHotKey {
            statusMessage = "已透過快捷鍵隱藏提詞視窗並暫停於第 \(displaySentenceNumber) / \(sentences.count) 句，可再按 \(hotKeyPreset.displayTitle) 或從選單列恢復。"
        } else {
            statusMessage = "已隱藏提詞視窗並暫停於第 \(displaySentenceNumber) / \(sentences.count) 句。"
        }
    }

    private func showOverlay() {
        let placement = panelController.syncPlacementMetadata(
            forWidth: panelWidth,
            preferredHeight: panelHeight
        )
        dockMode = placement.dockMode
        notchMetrics = placement.notchMetrics
        overlayBleedInsets = placement.bleedInsets

        let overlay = PrompterOverlayView(coordinator: self)
        panelController.show(
            rootView: overlay,
            preferredWidth: panelWidth,
            preferredHeight: panelHeight
        )
    }

    private func refreshOverlayLayoutIfVisible() {
        guard isOverlayVisible else { return }
        let overlay = PrompterOverlayView(coordinator: self)
        panelController.updateContent(
            rootView: overlay,
            preferredWidth: panelWidth,
            preferredHeight: panelHeight
        )
    }

    private func handleScriptTextChanged() {
        let updated = ScriptSegmenter.segment(scriptText)
        sentences = updated
        matcher.loadScript(scriptText)
        currentIndex = matcher.currentIndex
        isCompleted = matcher.isCompleted
        activeSpeechEpoch = matcher.sessionEpoch

        if updated.isEmpty && isSessionActive {
            stopSession()
        } else {
            refreshOverlayLayoutIfVisible()
        }
    }

    private func setupSpeechCallbacks() {
        speechEngine.onUpdate = { [weak self] update in
            self?.handleRecognitionUpdate(update)
        }
        speechEngine.onStateChange = { [weak self] state in
            guard let self else { return }
            self.engineState = state
            if case .failed(let reason) = state, self.isVoiceFollowing {
                self.matcher.setLocked(true)
                self.activeSpeechEpoch = self.matcher.sessionEpoch
                self.isVoiceFollowing = false
                self.isPaused = true
                self.audioLevel = 0
                self.statusMessage = "語音辨識中斷：\(reason)（已切換為暫停狀態，仍可手動操作）"
            }
        }
        speechEngine.onAudioLevel = { [weak self] level in
            guard let self else { return }
            if self.isVoiceFollowing && !self.isPaused && self.isOverlayVisible {
                self.audioLevel = min(max(level, 0), 1)
            } else {
                self.audioLevel = 0
            }
        }
    }

    private func handleRecognitionUpdate(_ update: RecognitionUpdate) {
        guard isSessionActive,
              isOverlayVisible,
              isVoiceFollowing,
              !isPaused,
              !isManualOnlyMode else {
            return
        }

        let decision = matcher.process(update, epoch: activeSpeechEpoch)
        let indexChanged = decision.currentIndex != currentIndex || decision.isCompleted != isCompleted
        currentIndex = decision.currentIndex
        isCompleted = decision.isCompleted

        if indexChanged {
            sentencePulseCounter += 1
            refreshOverlayLayoutIfVisible()
            if isCompleted {
                statusMessage = "講稿已全部朗讀完成。"
            } else {
                statusMessage = "語音跟讀中（\(selectedLanguage.displayName)｜第 \(displaySentenceNumber) / \(sentences.count) 句）"
            }
        }
    }

    private func extractContextualHints(from sentences: [ScriptSentence]) -> [String] {
        var hints: [String] = []
        var seen = Set<String>()

        // Preserve original-cased ASCII technical terms first (e.g., SwiftUI, SpeechAnalyzer, WebRTC).
        for sentence in sentences {
            let parts = sentence.text.split { character in
                !(character.isASCII && (character.isLetter || character.isNumber || character == "-" || character == "_"))
            }
            for part in parts {
                let word = String(part)
                if word.count >= 2, seen.insert(word).inserted {
                    hints.append(word)
                    if hints.count >= 100 {
                        return hints
                    }
                }
            }
        }

        for sentence in sentences {
            let trimmed = sentence.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, seen.insert(trimmed).inserted {
                hints.append(trimmed)
                if hints.count >= 100 {
                    return hints
                }
            }
        }

        return hints
    }
}
