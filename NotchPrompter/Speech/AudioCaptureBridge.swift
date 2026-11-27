import AVFoundation
import CoreMedia
import Foundation
import Speech

/// Thread-safe bridge between CoreAudio's real-time input tap and `SpeechAnalyzer`'s `AsyncStream`.
/// Handles format conversion, RMS level metering (15 Hz throttled), and 1.45s pause finalization.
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
        let sumSquares: Double

        if let floatChannels = buffer.floatChannelData {
            sumSquares = sumChannelSquares(
                floatChannels,
                channelCount: channelCount,
                frameLength: frameLength,
                stride: stride,
                scale: 1.0
            ) { Double($0) }
        } else if let int16Channels = buffer.int16ChannelData {
            sumSquares = sumChannelSquares(
                int16Channels,
                channelCount: channelCount,
                frameLength: frameLength,
                stride: stride,
                scale: 1.0 / 32768.0
            ) { Double($0) }
        } else if let int32Channels = buffer.int32ChannelData {
            sumSquares = sumChannelSquares(
                int32Channels,
                channelCount: channelCount,
                frameLength: frameLength,
                stride: stride,
                scale: 1.0 / 2147483648.0
            ) { Double($0) }
        } else {
            return 0
        }

        let meanSquare = sumSquares / Double(frameLength * channelCount)
        let rms = Float(sqrt(max(0, meanSquare)))
        return min(1.0, max(0.0, rms))
    }

    private static func sumChannelSquares<Sample>(
        _ channels: UnsafePointer<UnsafeMutablePointer<Sample>>,
        channelCount: Int,
        frameLength: Int,
        stride: Int,
        scale: Double,
        toDouble: (Sample) -> Double
    ) -> Double {
        var sumSquares: Double = 0
        for ch in 0..<channelCount {
            let samples = channels[ch]
            var idx = 0
            for _ in 0..<frameLength {
                let s = toDouble(samples[idx]) * scale
                sumSquares += s * s
                idx += stride
            }
        }
        return sumSquares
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
