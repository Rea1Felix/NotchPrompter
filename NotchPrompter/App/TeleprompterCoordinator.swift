import CoreGraphics
import Foundation
import NotchPrompterCore
import Observation
import SwiftUI

public enum PrompterSessionState: Equatable, Sendable {
    case idle
    case manual
    case voiceFollowing
    case paused
}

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
            Task { [weak self] in await self?.refreshPreflight() }
        }
    }

    public var preflight: PreflightSnapshot = PreflightSnapshot()

    public private(set) var sessionState: PrompterSessionState = .idle
    public private(set) var isOverlayVisible: Bool = false
    public private(set) var isOverlayHovered: Bool = false

    public var isSessionActive: Bool { sessionState != .idle }
    public var isVoiceFollowing: Bool { sessionState == .voiceFollowing }
    public var isPaused: Bool { sessionState == .paused }
    public var isManualOnlyMode: Bool { sessionState == .manual }

    public private(set) var dockMode: NotchDockMode = .dockedToNotch
    public private(set) var notchMetrics: NotchMetrics = .none
    public private(set) var overlayBleedInsets: GlowBleedInsets = .zero
    public private(set) var sentencePulseCounter: Int = 0

    public private(set) var sentences: [ScriptSentence] = []
    public private(set) var currentIndex: Int = 0
    public private(set) var isCompleted: Bool = false

    public var appearance = OverlayAppearanceConfig() {
        didSet {
            guard appearance != oldValue else { return }
            refreshOverlayLayoutIfVisible()
        }
    }

    public var readingContext: ReadingContextSnapshot {
        ReadingContextSnapshot.from(sentences: sentences, currentIndex: currentIndex, isCompleted: isCompleted)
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
        didSet { if hotKeyPreset != oldValue { applyHotKeyPreset(hotKeyPreset) } }
    }
    public var stepHotKeyPreset: StepHotKeyPreset = .controlShiftArrows {
        didSet { if stepHotKeyPreset != oldValue { applyStepHotKeyPreset(stepHotKeyPreset) } }
    }
    public var voiceFollowHotKeyPreset: VoiceFollowHotKeyPreset = .controlShiftSpace {
        didSet { if voiceFollowHotKeyPreset != oldValue { applyVoiceFollowHotKeyPreset(voiceFollowHotKeyPreset) } }
    }

    public var excludeFromCaptureAuxiliary: Bool = false {
        didSet { panelController.excludeFromCapture = excludeFromCaptureAuxiliary }
    }

    public private(set) var statusMessage: String = "尚未開始提詞，請先確認麥克風與語言模型狀態。"
    private var hideHotKeyResult = HotKeyRegistrationResult(isRegistered: false, statusMessage: "")
    private var stepHotKeyResult = HotKeyRegistrationResult(isRegistered: false, statusMessage: "")
    private var voiceFollowHotKeyResult = HotKeyRegistrationResult(isRegistered: false, statusMessage: "")
    public var hotKeyRegistered: Bool { hideHotKeyResult.isRegistered }
    public var hotKeyStatusMessage: String { hideHotKeyResult.statusMessage }
    public var stepHotKeyRegistered: Bool { stepHotKeyResult.isRegistered }
    public var stepHotKeyStatusMessage: String { stepHotKeyResult.statusMessage }
    public var voiceFollowHotKeyRegistered: Bool { voiceFollowHotKeyResult.isRegistered }
    public var voiceFollowHotKeyStatusMessage: String { voiceFollowHotKeyResult.statusMessage }
    public var hotKeyErrorMessages: [String] {
        [hideHotKeyResult, stepHotKeyResult, voiceFollowHotKeyResult]
            .compactMap { !$0.isRegistered && !$0.statusMessage.isEmpty ? $0.statusMessage : nil }
    }
    public private(set) var currentOverlayHeight: CGFloat = OverlaySizeLimits.defaultHeight
    public private(set) var audioLevel: Float = 0
    public private(set) var engineState: SpeechEngineState = .idle
    public private(set) var isStartingVoice: Bool = false

    public var isDownloadingModel: Bool {
        if case .downloading = preflight.assetReadiness { return true }
        return false
    }

    public var downloadProgress: Double {
        switch preflight.assetReadiness {
        case .downloading(_, let progress): return min(max(progress, 0), 1)
        case .ready: return 1.0
        default: return 0.0
        }
    }

    public var scriptMetrics: ScriptMetrics {
        ScriptMetrics.compute(from: sentences, language: selectedLanguage)
    }

    public var selectedScreenHasNotch: Bool {
        if let selectedScreenID, let matched = availableScreens.first(where: { $0.id == selectedScreenID }) {
            return matched.hasNotch
        }
        if selectedScreenID == nil && !availableScreens.isEmpty {
            return availableScreens.contains(where: { $0.isBuiltIn && $0.hasNotch })
        }
        return panelController.isScreenNotched(displayID: selectedScreenID)
    }

    public let panelController: PrompterPanelController
    public let hotKeyManager: GlobalHotKeyManager
    private let preflightService: any SpeechPreflightChecking
    private let speechEngine: any SpeechEngineControlling
    private let matcher: TeleprompterMatcher

    private var activeSpeechEpoch: Int = 0
    private var voiceStartGeneration: Int = 0
    private var lastMeasuredOverlayHeight: CGFloat = OverlaySizeLimits.defaultHeight
    private var isDownloadTaskRunning = false

    public init(
        panelController: PrompterPanelController? = nil,
        hotKeyManager: GlobalHotKeyManager? = nil,
        preflightService: (any SpeechPreflightChecking)? = nil,
        speechEngine: (any SpeechEngineControlling)? = nil
    ) {
        let defaultPreset = SampleScriptPreset.traditionalChinese
        let initialSentences = ScriptSegmenter.segment(defaultPreset.text)
        self.scriptText = defaultPreset.text
        self.selectedLanguage = defaultPreset.language
        self.sentences = initialSentences

        let controller = panelController ?? PrompterPanelController()
        self.panelController = controller
        self.hotKeyManager = hotKeyManager ?? GlobalHotKeyManager()
        self.preflightService = preflightService ?? SpeechPreflightService()
        self.speechEngine = speechEngine ?? AppleSpeechEngine()
        self.matcher = TeleprompterMatcher(sentences: initialSentences)
        self.matcher.setLocked(true)
        self.activeSpeechEpoch = self.matcher.sessionEpoch

        self.availableScreens = controller.availableScreens()
        self.dockMode = controller.dockMode
        self.notchMetrics = controller.currentNotchMetrics
        self.overlayBleedInsets = controller.currentBleedInsets

        bindPanelCallbacks(controller)
        setupSpeechCallbacks()
        applyHotKeyPreset(self.hotKeyPreset)
        applyStepHotKeyPreset(self.stepHotKeyPreset)
        applyVoiceFollowHotKeyPreset(self.voiceFollowHotKeyPreset)
    }

    public func refreshPreflight() async {
        preflight.microphone = preflightService.currentMicrophoneStatus()
        preflight.assetReadiness = .checking
        preflight.assetReadiness = await preflightService.checkLanguageReadiness(for: selectedLanguage)
    }

    public func requestMicrophonePermission() async {
        let state = await preflightService.requestMicrophoneAccess()
        preflight.microphone = state
        statusMessage = microphoneStatusMessage(for: state, duringVoiceStart: false)
    }

    public func openMicrophonePrivacySettings() {
        preflightService.openMicrophonePrivacySettings()
    }

    public func downloadSelectedLanguageModel() async {
        guard !isDownloadTaskRunning, !isDownloadingModel else { return }
        isDownloadTaskRunning = true
        defer { isDownloadTaskRunning = false }

        preflight.assetReadiness = .downloading(resolvedLocaleID: selectedLanguage.rawValue, progress: 0)
        statusMessage = "正在下載 \(selectedLanguage.displayName) 離線語音模型…"

        let finalReadiness = await preflightService.downloadModel(for: selectedLanguage) { [weak self] progress in
            guard let self else { return }
            self.preflight.assetReadiness = .downloading(resolvedLocaleID: self.selectedLanguage.rawValue, progress: progress)
        }

        preflight.assetReadiness = finalReadiness
        if case .ready = finalReadiness {
            statusMessage = "\(selectedLanguage.displayName) 離線語音模型已就緒。"
        } else if let blocked = readinessBlockedMessage(for: finalReadiness, duringVoiceStart: false) {
            statusMessage = blocked
        }
    }

    public func loadSampleScript(_ preset: SampleScriptPreset) {
        selectedLanguage = preset.language
        scriptText = preset.text
        statusMessage = "已載入「\(preset.title)」（共 \(sentences.count) 句）。"
    }

    public func importPlainText(from url: URL) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        do {
            let loadedText = try String(contentsOf: url, encoding: .utf8)
            guard !loadedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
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
        hideHotKeyResult = hotKeyManager.register(preset: preset) { [weak self] in self?.toggleOverlayFromHotKey() }
    }

    public func applyStepHotKeyPreset(_ preset: StepHotKeyPreset) {
        stepHotKeyResult = hotKeyManager.registerStepHotKeys(
            preset: preset,
            onPrevious: { [weak self] in self?.handleGlobalStepPreviousHotKey() },
            onNext: { [weak self] in self?.handleGlobalStepNextHotKey() }
        )
    }

    public func applyVoiceFollowHotKeyPreset(_ preset: VoiceFollowHotKeyPreset) {
        voiceFollowHotKeyResult = hotKeyManager.registerVoiceFollowHotKey(preset: preset) { [weak self] in self?.toggleVoiceFollowFromHotKey() }
    }

    public func increaseFontSize() { appearance.increaseFontSize() }
    public func decreaseFontSize() { appearance.decreaseFontSize() }

    public func resetOverlayPosition() {
        panelController.resetToDefaultPosition()
        statusMessage = "已將提詞視窗移回瀏海下方預設位置。"
    }

    private var overlayMaxAllowedHeight: CGFloat {
        let minAllowed = appearance.panelHeight
        if appearance.overflowMode == .autoExpandHeight || isOverlayHovered {
            return max(minAllowed, OverlaySizeLimits.maxAutoExpandedHeight)
        }
        return minAllowed
    }

    public func handleOverlayMeasuredHeight(_ height: CGFloat) {
        guard height.isFinite, height > 1 else { return }
        let minAllowed = appearance.panelHeight
        let targetHeight = min(max(minAllowed, ceil(height)), overlayMaxAllowedHeight)
        guard abs(targetHeight - lastMeasuredOverlayHeight) > 0.5 else { return }
        lastMeasuredOverlayHeight = targetHeight
        panelController.updateSize(CGSize(width: appearance.panelWidth, height: targetHeight))
        currentOverlayHeight = panelController.currentVisualHeight
    }

    public func startVoicePrompter() async {
        await startVoicePrompterInternal(resetIfCompleted: true)
    }

    public func startManualPrompter() {
        guard !sentences.isEmpty else {
            statusMessage = "講稿內容為空，請先輸入至少一句講稿。"
            return
        }

        Task { [speechEngine] in await speechEngine.stop() }
        if isCompleted {
            matcher.resetToStart()
            syncCursorFromMatcher(pulse: false)
        }

        voiceStartGeneration &+= 1
        matcher.setLocked(true)
        activeSpeechEpoch = matcher.sessionEpoch
        sessionState = .manual
        isOverlayVisible = true
        audioLevel = 0

        showOverlay()
        statusMessage = "已啟動手動提詞模式（第 \(displaySentenceNumber) / \(sentences.count) 句）。"
    }

    public func toggleOverlayFromHotKey() {
        if isOverlayVisible { hideOverlayInternal(triggeredByHotKey: true) } else { restoreOverlayPaused(triggeredByHotKey: true) }
    }

    public func hideOverlay() { hideOverlayInternal(triggeredByHotKey: false) }

    public func restoreOverlayPaused(triggeredByHotKey: Bool = false) {
        guard !sentences.isEmpty else {
            statusMessage = "講稿內容為空，請先開啟主視窗輸入講稿。"
            return
        }

        transitionToPaused(stopEngine: false)
        isOverlayVisible = true
        showOverlay()
        let prefix = triggeredByHotKey ? "已透過快捷鍵恢復顯示提詞視窗" : "已恢復顯示提詞視窗"
        statusMessage = "\(prefix)（暫停於第 \(displaySentenceNumber) / \(sentences.count) 句，按 \(voiceFollowHotKeyPreset.displayTitle) 繼續跟讀）。"
    }

    public func toggleOverlayVisibilityFromMainWindow() {
        if isOverlayVisible { hideOverlay() } else { restoreOverlayPaused() }
    }

    public func pauseVoiceFollow() {
        transitionToPaused(stopEngine: true)
        refreshOverlayLayoutIfVisible()
        statusMessage = "已暫停語音跟讀（第 \(displaySentenceNumber) / \(sentences.count) 句）。"
    }

    public func resumeVoiceFollow() {
        Task { [weak self] in await self?.startVoicePrompterInternal(resetIfCompleted: false) }
    }

    public func toggleVoiceFollowFromHotKey() {
        guard !isStartingVoice else { return }
        if isVoiceFollowing && isOverlayVisible { pauseVoiceFollow(); return }
        guard !sentences.isEmpty else {
            statusMessage = "講稿內容為空，請先輸入至少一句講稿。"
            return
        }
        let shouldReset = (sessionState == .idle)
        Task { [weak self] in await self?.startVoicePrompterInternal(resetIfCompleted: shouldReset) }
    }

    public func stepNext() {
        guard !sentences.isEmpty else { return }
        _ = matcher.stepNext()
        syncCursorFromMatcher(pulse: true)
        updateStepStatusMessage()
    }

    public func stepPrevious() {
        guard !sentences.isEmpty else { return }
        _ = matcher.stepPrevious()
        syncCursorFromMatcher(pulse: true)
        updateStepStatusMessage()
    }

    public func jumpToSentence(at index: Int) {
        guard !sentences.isEmpty else { return }
        _ = matcher.jumpTo(index)
        syncCursorFromMatcher(pulse: true)
        statusMessage = "已跳至第 \(displaySentenceNumber) / \(sentences.count) 句。"
    }

    public func resetToStart() {
        matcher.resetToStart()
        syncCursorFromMatcher(pulse: true)
        statusMessage = "已回到第 1 句。"
    }

    public func stopSession() {
        voiceStartGeneration &+= 1
        matcher.setLocked(true)
        sessionState = .idle
        isOverlayVisible = false
        isOverlayHovered = false
        audioLevel = 0
        panelController.hide()
        Task { [speechEngine] in await speechEngine.stop() }
        matcher.resetToStart()
        syncCursorFromMatcher(pulse: false)
        statusMessage = "已停止提詞。"
    }

    public func cleanupBeforeTermination() {
        voiceStartGeneration &+= 1
        matcher.setLocked(true)
        isOverlayHovered = false
        panelController.hide()
        hotKeyManager.unregisterAll()
        Task { [speechEngine] in await speechEngine.stop() }
    }

    public var displaySentenceNumber: Int { readingContext.displayNumber }

    public var menuBarStatusSummary: String {
        guard !sentences.isEmpty else { return "待機中（尚未載入講稿）" }
        if sessionState == .idle { return "待機中（共 \(sentences.count) 句）" }
        if !isOverlayVisible { return "已隱藏（暫停於第 \(displaySentenceNumber) / \(sentences.count) 句）" }
        if isCompleted { return "已完成朗讀（共 \(sentences.count) / \(sentences.count) 句）" }
        switch sessionState {
        case .manual: return "手動提詞中（第 \(displaySentenceNumber) / \(sentences.count) 句）"
        case .paused: return "已暫停（第 \(displaySentenceNumber) / \(sentences.count) 句）"
        case .voiceFollowing: return "語音跟讀中（第 \(displaySentenceNumber) / \(sentences.count) 句）"
        case .idle: return "待機中（共 \(sentences.count) 句）"
        }
    }

    private func bindPanelCallbacks(_ controller: PrompterPanelController) {
        controller.onAvailableScreensChanged = { [weak self] in
            self?.availableScreens = self?.panelController.availableScreens() ?? []
        }
        controller.onDockStateChanged = { [weak self] mode, metrics, bleed in
            guard let self else { return }
            self.dockMode = mode
            self.notchMetrics = metrics
            self.overlayBleedInsets = bleed
        }
        controller.onHoverChanged = { [weak self] hovered in
            guard let self, self.isOverlayHovered != hovered else { return }
            self.isOverlayHovered = hovered
            self.refreshOverlayLayoutIfVisible()
        }
    }

    private func syncCursorFromMatcher(pulse: Bool) {
        currentIndex = matcher.currentIndex
        isCompleted = matcher.isCompleted
        activeSpeechEpoch = matcher.sessionEpoch
        if pulse {
            sentencePulseCounter += 1
            refreshOverlayLayoutIfVisible()
        }
    }

    private func transitionToPaused(stopEngine: Bool) {
        voiceStartGeneration &+= 1
        matcher.setLocked(true)
        activeSpeechEpoch = matcher.sessionEpoch
        sessionState = .paused
        audioLevel = 0
        if stopEngine { Task { [speechEngine] in await speechEngine.stop() } }
    }

    private func updateStepStatusMessage() {
        if isCompleted {
            statusMessage = "講稿已全部朗讀完成。"
            return
        }
        switch sessionState {
        case .manual: statusMessage = "手動提詞中（第 \(displaySentenceNumber) / \(sentences.count) 句）。"
        case .voiceFollowing: statusMessage = "語音跟讀中（\(selectedLanguage.displayName)｜第 \(displaySentenceNumber) / \(sentences.count) 句）"
        case .paused: statusMessage = "已暫停於第 \(displaySentenceNumber) / \(sentences.count) 句。"
        case .idle: statusMessage = "已切換至第 \(displaySentenceNumber) / \(sentences.count) 句。"
        }
    }

    private func microphoneStatusMessage(for state: MicrophonePermissionState, duringVoiceStart: Bool) -> String {
        switch state {
        case .authorized:
            return "麥克風已授權，您可以開始語音跟讀提詞。"
        case .denied:
            return duringVoiceStart
                ? "尚未授權麥克風權限，請於系統設定開啟權限，或改用「手動提詞」。"
                : "麥克風權限已拒絕，請前往系統設定開啟「麥克風」權限，或先使用手動提詞。"
        case .restricted:
            return duringVoiceStart
                ? "系統限制存取麥克風，無法啟用語音跟讀，請改用「手動提詞」。"
                : "麥克風受系統管理限制無法使用，您仍可使用手動提詞。"
        case .notDetermined:
            return duringVoiceStart ? "尚未取得麥克風權限，無法啟用語音跟讀。" : "尚未取得麥克風權限。"
        }
    }

    private func readinessBlockedMessage(for readiness: SpeechAssetReadiness, duringVoiceStart: Bool) -> String? {
        switch readiness {
        case .ready: return nil
        case .needsDownload:
            return duringVoiceStart
                ? "\(selectedLanguage.displayName) 離線語音模型尚未下載，請先點擊「下載語言模型」，或先使用「手動提詞」。"
                : "語言模型尚未完成安裝，請稍後再試或先使用手動提詞。"
        case .downloading: return duringVoiceStart ? "語言模型仍在下載中，請稍候完成，或先使用「手動提詞」。" : nil
        case .checking: return duringVoiceStart ? "仍在檢查語音模型狀態，請稍候。" : nil
        case .unsupportedDevice(let reason), .unsupportedLanguage(let reason), .failed(let reason): return reason
        }
    }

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
            statusMessage = microphoneStatusMessage(for: preflight.microphone, duringVoiceStart: true)
            return
        }

        let readiness = await preflightService.checkLanguageReadiness(for: selectedLanguage)
        preflight.assetReadiness = readiness
        if let blocked = readinessBlockedMessage(for: readiness, duringVoiceStart: true) {
            statusMessage = blocked
            return
        }

        if resetIfCompleted && isCompleted {
            matcher.resetToStart()
            syncCursorFromMatcher(pulse: false)
        }

        voiceStartGeneration &+= 1
        let generation = voiceStartGeneration
        sessionState = .voiceFollowing
        isOverlayVisible = true
        matcher.setLocked(false)
        activeSpeechEpoch = matcher.sessionEpoch

        showOverlay()
        statusMessage = "正在啟動裝置端語音跟讀…"

        do {
            try await speechEngine.start(language: selectedLanguage, contextualHints: ContextualHintExtractor.extract(from: sentences))
            guard isOverlayVisible, sessionState == .voiceFollowing, voiceStartGeneration == generation else {
                await speechEngine.stop()
                return
            }
            statusMessage = "語音跟讀中（\(selectedLanguage.displayName)｜第 \(displaySentenceNumber) / \(sentences.count) 句）"
        } catch {
            guard isOverlayVisible, sessionState == .voiceFollowing, voiceStartGeneration == generation else { return }
            transitionToPaused(stopEngine: false)
            statusMessage = "無法啟動語音辨識：\(error.localizedDescription)（已維持暫停狀態，仍可手動操作）"
        }
    }

    private func hideOverlayInternal(triggeredByHotKey: Bool) {
        isOverlayVisible = false
        isOverlayHovered = false
        transitionToPaused(stopEngine: true)
        panelController.hide()

        if sentences.isEmpty {
            statusMessage = "已隱藏提詞視窗。"
        } else if triggeredByHotKey {
            statusMessage = "已透過快捷鍵隱藏提詞視窗並暫停於第 \(displaySentenceNumber) / \(sentences.count) 句，可再按 \(hotKeyPreset.displayTitle) 或從選單列恢復。"
        } else {
            statusMessage = "已隱藏提詞視窗並暫停於第 \(displaySentenceNumber) / \(sentences.count) 句。"
        }
    }

    private func showOverlay() {
        let placement = panelController.syncPlacementMetadata(forWidth: appearance.panelWidth, preferredHeight: appearance.panelHeight)
        dockMode = placement.dockMode
        notchMetrics = placement.notchMetrics
        overlayBleedInsets = placement.bleedInsets

        panelController.show(
            rootView: PrompterOverlayView(coordinator: self),
            preferredWidth: appearance.panelWidth,
            preferredHeight: appearance.panelHeight,
            maxHeight: overlayMaxAllowedHeight
        )
        lastMeasuredOverlayHeight = panelController.currentVisualHeight
        currentOverlayHeight = lastMeasuredOverlayHeight
    }

    private func refreshOverlayLayoutIfVisible() {
        guard isOverlayVisible else { return }
        panelController.updateContent(
            rootView: PrompterOverlayView(coordinator: self),
            preferredWidth: appearance.panelWidth,
            preferredHeight: appearance.panelHeight,
            maxHeight: overlayMaxAllowedHeight
        )
        lastMeasuredOverlayHeight = panelController.currentVisualHeight
        currentOverlayHeight = lastMeasuredOverlayHeight
    }

    private func handleGlobalStepPreviousHotKey() {
        guard !sentences.isEmpty, isSessionActive || isOverlayVisible else { return }
        stepPrevious()
    }

    private func handleGlobalStepNextHotKey() {
        guard !sentences.isEmpty, isSessionActive || isOverlayVisible else { return }
        stepNext()
    }

    private func handleScriptTextChanged() {
        let updated = ScriptSegmenter.segment(scriptText)
        sentences = updated
        matcher.loadScript(scriptText)
        syncCursorFromMatcher(pulse: false)
        if updated.isEmpty && isSessionActive { stopSession() } else { refreshOverlayLayoutIfVisible() }
    }

    private func setupSpeechCallbacks() {
        speechEngine.onUpdate = { [weak self] update in self?.handleRecognitionUpdate(update) }
        speechEngine.onStateChange = { [weak self] state in
            guard let self else { return }
            self.engineState = state
            if case .failed(let reason) = state, self.isVoiceFollowing {
                self.transitionToPaused(stopEngine: false)
                self.statusMessage = "語音辨識中斷：\(reason)（已切換為暫停狀態，仍可手動操作）"
            }
        }
        speechEngine.onAudioLevel = { [weak self] level in
            guard let self else { return }
            self.audioLevel = (self.isVoiceFollowing && self.isOverlayVisible) ? min(max(level, 0), 1) : 0
        }
    }

    private func handleRecognitionUpdate(_ update: RecognitionUpdate) {
        guard sessionState == .voiceFollowing, isOverlayVisible else { return }
        let decision = matcher.process(update, epoch: activeSpeechEpoch)
        let indexChanged = decision.currentIndex != currentIndex || decision.isCompleted != isCompleted
        currentIndex = decision.currentIndex
        isCompleted = decision.isCompleted
        if indexChanged {
            sentencePulseCounter += 1
            refreshOverlayLayoutIfVisible()
            statusMessage = isCompleted ? "講稿已全部朗讀完成。" : "語音跟讀中（\(selectedLanguage.displayName)｜第 \(displaySentenceNumber) / \(sentences.count) 句）"
        }
    }
}
