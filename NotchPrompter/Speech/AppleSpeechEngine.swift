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
public final class AppleSpeechEngine {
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

            let uniqueHints = Self.sanitizeHints(contextualHints)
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

            let tapFrameCount = AVAudioFrameCount(
                max(4096, min(16384, Int((inputFormat.sampleRate * 0.1).rounded())))
            )
            // Pass format: nil so hardware route / Bluetooth profile switches never fail tap delivery;
            // AudioCaptureBridge rebuilds AVAudioConverter automatically if buffer format changes.
            inputNode.installTap(
                onBus: 0,
                bufferSize: tapFrameCount,
                format: nil,
                block: bridge.makeTapBlock()
            )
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

                        let segmentID = segmentTracker.segmentID(for: result.range, isFinal: result.isFinal)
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

    private func recoverAudioEngineAfterRouteChange(_ audioEngine: AVAudioEngine, bridge: AudioCaptureBridge) {
        guard !audioEngine.isRunning else { return }
        let inputNode = audioEngine.inputNode
        let currentFormat = inputNode.outputFormat(forBus: 0)
        guard currentFormat.sampleRate > 0, currentFormat.channelCount > 0 else { return }

        if hasInstalledTap {
            inputNode.removeTap(onBus: 0)
            hasInstalledTap = false
        }
        let tapFrameCount = AVAudioFrameCount(
            max(4096, min(16384, Int((currentFormat.sampleRate * 0.1).rounded())))
        )
        inputNode.installTap(
            onBus: 0,
            bufferSize: tapFrameCount,
            format: nil,
            block: bridge.makeTapBlock()
        )
        hasInstalledTap = true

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

    private static func sanitizeHints(_ rawHints: [String], maxCount: Int = 100) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        result.reserveCapacity(min(rawHints.count, maxCount))

        for hint in rawHints {
            let trimmed = hint.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else {
                continue
            }
            result.append(trimmed)
            if result.count >= maxCount {
                break
            }
        }
        return result
    }
}

/// Assigns stable utterance segment IDs across volatile updates whose `range.start`
/// can shift forward when `SpeechTranscriber` trims leading silence upon finalization.
struct UtteranceSegmentTracker: Sendable {
    private var nextSequenceNumber: Int = 0
    private var activeSegmentID: String?
    private var activeRangeStart: TimeInterval = 0
    private var activeRangeEnd: TimeInterval = 0

    mutating func segmentID(for range: CMTimeRange, isFinal: Bool) -> String {
        let startRaw = range.start.seconds
        let durationRaw = range.duration.seconds
        let start = (startRaw.isFinite && startRaw >= 0) ? startRaw : activeRangeStart
        let duration = (durationRaw.isFinite && durationRaw >= 0) ? durationRaw : 0
        let end = start + duration

        let resolvedID: String
        if let currentID = activeSegmentID,
           start >= activeRangeStart - 0.50,
           start <= activeRangeEnd + 0.35 {
            resolvedID = currentID
            activeRangeStart = min(activeRangeStart, start)
            activeRangeEnd = max(activeRangeEnd, end)
        } else {
            nextSequenceNumber += 1
            let bucket = (startRaw.isFinite && startRaw >= 0) ? Int((start * 10).rounded()) : nextSequenceNumber
            resolvedID = "seg-\(nextSequenceNumber)-\(bucket)"
            activeSegmentID = resolvedID
            activeRangeStart = start
            activeRangeEnd = end
        }

        if isFinal {
            activeSegmentID = nil
        }
        return resolvedID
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

final class AudioCaptureBridge: @unchecked Sendable {
    private let lock = NSLock()
    private var converter: AVAudioConverter?
    private let targetFormat: AVAudioFormat
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let onAudioLevel: @Sendable (Float) -> Void
    private let onPauseDetected: @Sendable (CMTime) -> Void

    private var isStopped = false
    private var processedFrames: Int64 = 0
    private var lastLevelEmitUptime: TimeInterval = 0
    private var hasSpeechSinceLastFinalize = false
    private var lastSpeechEndFrames: Int64 = 0

    private let speechRMSThreshold: Float = 0.008
    private let pauseDurationSeconds: TimeInterval = 1.45
    private let finalizeTailBufferSeconds: TimeInterval = 0.40
    private let levelEmitInterval: TimeInterval = 1.0 / 15.0

    init(
        initialConverter: AVAudioConverter,
        targetFormat: AVAudioFormat,
        continuation: AsyncStream<AnalyzerInput>.Continuation,
        onAudioLevel: @escaping @Sendable (Float) -> Void,
        onPauseDetected: @escaping @Sendable (CMTime) -> Void
    ) {
        self.converter = initialConverter
        self.targetFormat = targetFormat
        self.continuation = continuation
        self.onAudioLevel = onAudioLevel
        self.onPauseDetected = onPauseDetected
    }

    func makeTapBlock() -> AVAudioNodeTapBlock {
        { [weak self] buffer, _ in
            self?.processAudioBuffer(buffer)
        }
    }

    func stop() {
        let alreadyStopped = lock.withLock {
            let previous = isStopped
            isStopped = true
            return previous
        }

        if !alreadyStopped {
            continuation.finish()
        }
    }

    func processAudioBuffer(_ inputBuffer: AVAudioPCMBuffer) {
        guard inputBuffer.frameLength > 0 else { return }

        let rms = Self.computeRMS(from: inputBuffer)
        let uiLevel = Self.normalizedUILevel(fromRMS: rms)

        var levelToEmit: Float?
        var pauseTimeToFinalize: CMTime?

        lock.lock()
        if isStopped {
            lock.unlock()
            return
        }

        if let activeConverter = ensureConverterLocked(for: inputBuffer.format) {
            let ratio = targetFormat.sampleRate / max(1.0, inputBuffer.format.sampleRate)
            let estimatedFrames = AVAudioFrameCount((Double(inputBuffer.frameLength) * ratio).rounded(.up)) + 64
            let outputCapacity = max(estimatedFrames, 1024)

            var supplied = false
            var iterations = 0
            while iterations < 4 {
                iterations += 1
                guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outputCapacity) else {
                    break
                }
                var conversionError: NSError?
                let status = activeConverter.convert(to: outputBuffer, error: &conversionError) { _, outStatus in
                    if supplied {
                        outStatus.pointee = .noDataNow
                        return nil
                    }
                    supplied = true
                    outStatus.pointee = .haveData
                    return inputBuffer
                }

                guard conversionError == nil,
                      status == .haveData || status == .inputRanDry,
                      outputBuffer.frameLength > 0 else {
                    break
                }

                processedFrames += Int64(outputBuffer.frameLength)
                continuation.yield(AnalyzerInput(buffer: outputBuffer))

                if status != .haveData || outputBuffer.frameLength < outputCapacity {
                    break
                }
            }
        }

        let now = ProcessInfo.processInfo.systemUptime
        if now - lastLevelEmitUptime >= levelEmitInterval {
            lastLevelEmitUptime = now
            levelToEmit = uiLevel
        }

        let targetSampleRate = max(1.0, targetFormat.sampleRate)
        if rms >= speechRMSThreshold {
            hasSpeechSinceLastFinalize = true
            lastSpeechEndFrames = processedFrames
        } else if hasSpeechSinceLastFinalize, processedFrames > lastSpeechEndFrames {
            let silenceSeconds = Double(processedFrames - lastSpeechEndFrames) / targetSampleRate
            if silenceSeconds >= pauseDurationSeconds {
                hasSpeechSinceLastFinalize = false
                let tailFrames = Int64((finalizeTailBufferSeconds * targetSampleRate).rounded())
                let safeFinalizeFrames = min(processedFrames, lastSpeechEndFrames + tailFrames)
                let timescale = CMTimeScale(max(1, Int32(targetSampleRate.rounded())))
                pauseTimeToFinalize = CMTime(value: safeFinalizeFrames, timescale: timescale)
            }
        }
        lock.unlock()

        if let levelToEmit {
            onAudioLevel(levelToEmit)
        }
        if let pauseTimeToFinalize {
            onPauseDetected(pauseTimeToFinalize)
        }
    }

    private func ensureConverterLocked(for inputFormat: AVAudioFormat) -> AVAudioConverter? {
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            return nil
        }
        if let existing = converter, Self.formatsMatch(existing.inputFormat, inputFormat) {
            return existing
        }
        guard let rebuilt = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            return nil
        }
        rebuilt.downmix = true
        converter = rebuilt
        return rebuilt
    }

    private static func formatsMatch(_ lhs: AVAudioFormat, _ rhs: AVAudioFormat) -> Bool {
        lhs.sampleRate == rhs.sampleRate &&
        lhs.channelCount == rhs.channelCount &&
        lhs.commonFormat == rhs.commonFormat &&
        lhs.isInterleaved == rhs.isInterleaved
    }

    private static func computeRMS(from buffer: AVAudioPCMBuffer) -> Float {
        let frameLength = Int(buffer.frameLength)
        let channelCount = max(1, Int(buffer.format.channelCount))
        guard frameLength > 0 else { return 0 }

        let stride = max(1, buffer.stride)
        var sumSquares: Double = 0

        if let floatChannels = buffer.floatChannelData {
            for ch in 0..<channelCount {
                let samples = floatChannels[ch]
                var idx = 0
                for _ in 0..<frameLength {
                    let s = Double(samples[idx])
                    sumSquares += s * s
                    idx += stride
                }
            }
        } else if let int16Channels = buffer.int16ChannelData {
            let scale = 1.0 / 32768.0
            for ch in 0..<channelCount {
                let samples = int16Channels[ch]
                var idx = 0
                for _ in 0..<frameLength {
                    let s = Double(samples[idx]) * scale
                    sumSquares += s * s
                    idx += stride
                }
            }
        } else if let int32Channels = buffer.int32ChannelData {
            let scale = 1.0 / 2147483648.0
            for ch in 0..<channelCount {
                let samples = int32Channels[ch]
                var idx = 0
                for _ in 0..<frameLength {
                    let s = Double(samples[idx]) * scale
                    sumSquares += s * s
                    idx += stride
                }
            }
        } else {
            return 0
        }

        let meanSquare = sumSquares / Double(frameLength * channelCount)
        let rms = Float(sqrt(max(0, meanSquare)))
        return min(1.0, max(0.0, rms))
    }

    private static func normalizedUILevel(fromRMS rms: Float) -> Float {
        guard rms > 1e-5 else { return 0 }
        let db = 20.0 * log10(rms)
        let minDB: Float = -55.0
        let maxDB: Float = -8.0
        let normalized = (db - minDB) / (maxDB - minDB)
        return min(1.0, max(0.0, normalized))
    }
}
