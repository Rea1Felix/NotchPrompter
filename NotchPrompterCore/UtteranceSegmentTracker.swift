import Foundation

/// Assigns stable utterance segment IDs across volatile updates whose `range.start`
/// can shift forward when `SpeechTranscriber` trims leading silence upon finalization.
public struct UtteranceSegmentTracker: Sendable {
    private var nextSequenceNumber: Int = 0
    private var activeSegmentID: String?
    private var activeRangeStart: TimeInterval = 0
    private var activeRangeEnd: TimeInterval = 0

    public init() {}

    public mutating func segmentID(
        startSeconds: TimeInterval,
        durationSeconds: TimeInterval,
        isFinal: Bool
    ) -> String {
        let start = (startSeconds.isFinite && startSeconds >= 0) ? startSeconds : activeRangeStart
        let duration = (durationSeconds.isFinite && durationSeconds >= 0) ? durationSeconds : 0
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
            let bucket = (startSeconds.isFinite && startSeconds >= 0)
                ? Int((start * 10).rounded())
                : nextSequenceNumber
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
