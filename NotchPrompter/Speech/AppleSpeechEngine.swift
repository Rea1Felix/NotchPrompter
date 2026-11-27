import AVFoundation
import CoreMedia
import Foundation
import NotchPrompterCore
import Speech

public enum SpeechEngineState: Equatable, Sendable {
    case idle
    case starting
    case listening
    case failed(String)
}

@MainActor
public protocol SpeechEngineControlling: AnyObject {
    var onUpdate: ((RecognitionUpdate) -> Void)? { get set }
    var onStateChange: ((SpeechEngineState) -> Void)? { get set }
    var onAudioLevel: ((Float) -> Void)? { get set }
    func start(language: RecognitionLanguage, contextualHints: [String]) async throws
    func stop() async
}

@MainActor
public final class AppleSpeechEngine: SpeechEngineControlling {
    public var onUpdate: ((RecognitionUpdate) -> Void)?
    public var onStateChange: ((SpeechEngineState) -> Void)?
    public var onAudioLevel: ((Float) -> Void)?

    private var state: SpeechEngineState = .idle
    private var sessionGeneration: UInt64 = 0
    private var activeAudioEngine: AVAudioEngine?
    private var hasInstalledTap = false
    private var activeBridge: AudioCaptureBridge?
    private var activeAnalyzer: SpeechAnalyzer?
    private var resultsTask: Task<Void, Never>?
    private var configObserver: NSObjectProtocol?
    private var finalizeTasks: [UUID: Task<Void, Never>] = [:]

    public init() {}

    public func start(language: RecognitionLanguage, contextualHints: [String]) async throws {
        if activeAudioEngine != nil || activeAnalyzer != nil || activeBridge != nil || resultsTask != nil || state == .starting || state == .listening {
            await stop()
        }

        sessionGeneration &+= 1
        let myGeneration = sessionGeneration
        setState(.starting)

        var localAnalyzer: SpeechAnalyzer?
        var localAudioEngine: AVAudioEngine?
        var localHasTap = false
        var localBridge: AudioCaptureBridge?
        var localResultsTask: Task<Void, Never>?
        var localConfigObserver: NSObjectProtocol?

        do {
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
                throw SpeechEngineError.microphoneUnauthorized
            }

            guard SpeechTranscriber.isAvailable else {
                throw SpeechEngineError.speechUnavailable
            }

            guard let resolvedLocale = await SpeechTranscriber.supportedLocale(equivalentTo: language.locale) else {
                throw SpeechEngineError.unsupportedLanguage(language.displayName)
            }
            try ensureActiveSession(myGeneration)

            let transcriber = SpeechAssetSupport.makeTranscriber(for: resolvedLocale)
            let moduleStatus = await AssetInventory.status(forModules: [transcriber])
            try ensureActiveSession(myGeneration)
            if moduleStatus == .unsupported {
                throw SpeechEngineError.unsupportedLanguage(language.displayName)
            }

            let pendingInstall = try await SpeechAssetSupport.installationRequest(
                supporting: [transcriber],
                for: resolvedLocale
            )
            try ensureActiveSession(myGeneration)
            if pendingInstall != nil {
                throw SpeechEngineError.modelNotInstalled(language.displayName)
            }

            let audioEngine = AVAudioEngine()
            localAudioEngine = audioEngine
            let inputNode = audioEngine.inputNode
            let inputFormat = inputNode.outputFormat(forBus: 0)
            guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
                throw SpeechEngineError.noAudioInput
            }

            let resolvedTargetFormat: AVAudioFormat?
            if let best = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) {
                resolvedTargetFormat = best
            } else if let considering = await SpeechAnalyzer.bestAvailableAudioFormat(
                compatibleWith: [transcriber],
                considering: inputFormat
            ) {
                resolvedTargetFormat = considering
            } else {
                resolvedTargetFormat = await transcriber.availableCompatibleAudioFormats.first
            }
            try ensureActiveSession(myGeneration)

            guard let targetFormat = resolvedTargetFormat,
                  let initialConverter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
                throw SpeechEngineError.unsupportedAudioFormat
            }
            initialConverter.downmix = true

            let uniqueHints = ContextualHintExtractor.sanitize(contextualHints)
            let context = AnalysisContext()
            if !uniqueHints.isEmpty {
                context.contextualStrings[.general] = uniqueHints
            }

            let analyzer = SpeechAnalyzer(
                modules: [transcriber],
                options: SpeechAnalyzer.Options(
                    priority: .userInitiated,
                    modelRetention: .processLifetime
                )
            )
            localAnalyzer = analyzer

            try await analyzer.setContext(context)
            try ensureActiveSession(myGeneration)

            try await analyzer.prepareToAnalyze(in: targetFormat)
            try ensureActiveSession(myGeneration)

            let (inputStream, continuation) = AsyncStream.makeStream(
                of: AnalyzerInput.self,
                bufferingPolicy: .unbounded
            )

            let bridge = AudioCaptureBridge(
                initialConverter: initialConverter,
                targetFormat: targetFormat,
                continuation: continuation,
                onAudioLevel: { [weak self] level in
                    Task { @MainActor [weak self] in
                        guard let self, self.sessionGeneration == myGeneration else { return }
                        self.onAudioLevel?(level)
                    }
                },
                onPauseDetected: { [weak self, analyzer] currentTime in
                    Task { @MainActor [weak self] in
                        guard let self, self.sessionGeneration == myGeneration else { return }
                        self.scheduleFinalize(analyzer: analyzer, through: currentTime)
                    }
                }
            )
            localBridge = bridge

            installInputTap(on: audioEngine, format: inputFormat, bridge: bridge)
            localHasTap = true

            localConfigObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: audioEngine,
                queue: .main
            ) { [weak self, weak audioEngine] _ in
                Task { @MainActor [weak self, weak audioEngine] in
                    guard let self,
                          self.sessionGeneration == myGeneration,
                          let audioEngine,
                          self.activeAudioEngine === audioEngine,
                          let activeBridge = self.activeBridge else { return }
                    self.recoverAudioEngineAfterRouteChange(audioEngine, bridge: activeBridge)
                }
            }

            audioEngine.prepare()
            try audioEngine.start()
            try ensureActiveSession(myGeneration)

            let resultConsumer = Task { @MainActor [weak self] in
                var segmentTracker = UtteranceSegmentTracker()
                do {
                    for try await result in transcriber.results {
                        if Task.isCancelled { break }
                        guard let self, self.sessionGeneration == myGeneration else { break }

                        let segmentID = segmentTracker.segmentID(
                            startSeconds: result.range.start.seconds,
                            durationSeconds: result.range.duration.seconds,
                            isFinal: result.isFinal
                        )
                        let plain = String(result.text.characters)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !plain.isEmpty else { continue }

                        let rawSeconds = result.range.start.seconds
                        let timestamp: TimeInterval = (rawSeconds.isFinite && rawSeconds >= 0) ? rawSeconds : 0

                        let update = RecognitionUpdate(
                            segmentID: segmentID,
                            text: plain,
                            isFinal: result.isFinal,
                            timestamp: timestamp
                        )
                        self.onUpdate?(update)
                    }

                    if let self, self.sessionGeneration == myGeneration, !Task.isCancelled {
                        await self.stop()
                    }
                } catch is CancellationError {
                    // Normal cancellation during stop().
                } catch {
                    if let self, self.sessionGeneration == myGeneration, !Task.isCancelled {
                        await self.handleStreamFailure(error)
                    }
                }
            }
            localResultsTask = resultConsumer

            self.activeAnalyzer = analyzer
            self.activeAudioEngine = audioEngine
            self.hasInstalledTap = true
            self.activeBridge = bridge
            self.resultsTask = resultConsumer
            self.configObserver = localConfigObserver

            try await analyzer.start(inputSequence: inputStream)
            try ensureActiveSession(myGeneration)

            setState(.listening)
        } catch {
            if let observer = localConfigObserver {
                NotificationCenter.default.removeObserver(observer)
            }
            localResultsTask?.cancel()
            localBridge?.stop()
            if localHasTap, let engine = localAudioEngine {
                engine.inputNode.removeTap(onBus: 0)
            }
            localAudioEngine?.stop()
            if let analyzer = localAnalyzer {
                await analyzer.cancelAndFinishNow()
            }

            if sessionGeneration == myGeneration {
                clearActiveReferences()
                onAudioLevel?(0)
                if error is CancellationError {
                    setState(.idle)
                } else {
                    setState(.failed(error.localizedDescription))
                }
            }
            throw error
        }
    }

    public func stop() async {
        sessionGeneration &+= 1

        let analyzer = activeAnalyzer
        let audioEngine = activeAudioEngine
        let shouldRemoveTap = hasInstalledTap
        let bridge = activeBridge
        let consumerTask = resultsTask
        let observer = configObserver
        let pendingFinalizes = finalizeTasks

        clearActiveReferences()

        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        consumerTask?.cancel()
        for task in pendingFinalizes.values {
            task.cancel()
        }
        bridge?.stop()

        if shouldRemoveTap, let audioEngine {
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        audioEngine?.stop()

        if let analyzer {
            await analyzer.cancelAndFinishNow()
        }

        onAudioLevel?(0)
        setState(.idle)
    }

    private func ensureActiveSession(_ expectedGeneration: UInt64) throws {
        try Task.checkCancellation()
        if sessionGeneration != expectedGeneration {
            throw CancellationError()
        }
    }

    private func installInputTap(
        on audioEngine: AVAudioEngine,
        format: AVAudioFormat,
        bridge: AudioCaptureBridge
    ) {
        let inputNode = audioEngine.inputNode
        if hasInstalledTap {
            inputNode.removeTap(onBus: 0)
            hasInstalledTap = false
        }
        let tapFrameCount = AVAudioFrameCount(
            max(4096, min(16384, Int((format.sampleRate * 0.1).rounded())))
        )
        // Pass format: nil so hardware route / Bluetooth profile switches never fail tap delivery;
        // AudioCaptureBridge rebuilds AVAudioConverter automatically if buffer format changes.
        inputNode.installTap(
            onBus: 0,
            bufferSize: tapFrameCount,
            format: nil,
            block: bridge.makeTapBlock()
        )
        hasInstalledTap = true
    }

    private func recoverAudioEngineAfterRouteChange(_ audioEngine: AVAudioEngine, bridge: AudioCaptureBridge) {
        guard !audioEngine.isRunning else { return }
        let currentFormat = audioEngine.inputNode.outputFormat(forBus: 0)
        guard currentFormat.sampleRate > 0, currentFormat.channelCount > 0 else { return }

        installInputTap(on: audioEngine, format: currentFormat, bridge: bridge)

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            Task { [weak self] in
                await self?.handleStreamFailure(error)
            }
        }
    }

    private func handleStreamFailure(_ error: Error) async {
        let message = "語音辨識中斷：\(error.localizedDescription)"
        await stop()
        setState(.failed(message))
    }

    private func scheduleFinalize(analyzer: SpeechAnalyzer, through time: CMTime) {
        let id = UUID()
        let task = Task { @MainActor [weak self] in
            defer {
                self?.finalizeTasks.removeValue(forKey: id)
            }
            try? await analyzer.finalize(through: time)
        }
        finalizeTasks[id] = task
    }

    private func clearActiveReferences() {
        activeAnalyzer = nil
        activeAudioEngine = nil
        hasInstalledTap = false
        activeBridge = nil
        resultsTask = nil
        configObserver = nil
        finalizeTasks.removeAll()
    }

    private func setState(_ newState: SpeechEngineState) {
        guard state != newState else { return }
        state = newState
        onStateChange?(newState)
    }
}

private enum SpeechEngineError: LocalizedError {
    case microphoneUnauthorized
    case speechUnavailable
    case unsupportedLanguage(String)
    case modelNotInstalled(String)
    case noAudioInput
    case unsupportedAudioFormat

    var errorDescription: String? {
        switch self {
        case .microphoneUnauthorized:
            return "尚未取得麥克風權限，請先允許存取麥克風或改用手動提詞。"
        case .speechUnavailable:
            return "此裝置不支援 macOS 26 即時裝置端語音辨識（SpeechTranscriber），仍可使用手動提詞。"
        case .unsupportedLanguage(let displayName):
            return "系統目前不支援「\(displayName)」的裝置端辨識，仍可使用手動提詞。"
        case .modelNotInstalled(let displayName):
            return "尚未下載「\(displayName)」的裝置端語音模型，請先下載模型或改用手動提詞。"
        case .noAudioInput:
            return "找不到可用的麥克風輸入裝置，請檢查音訊輸入設定。"
        case .unsupportedAudioFormat:
            return "找不到與語音辨識引擎相容的音訊格式，或無法建立音訊轉換器。"
        }
    }
}
