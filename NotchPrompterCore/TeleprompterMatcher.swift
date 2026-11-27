import Foundation

public final class TeleprompterMatcher {
    public struct Configuration: Sendable, Equatable {
        public var lookaheadWindow: Int = 3

        public init(lookaheadWindow: Int = 3) {
            self.lookaheadWindow = lookaheadWindow
        }
    }

    public private(set) var sentences: [ScriptSentence]
    public private(set) var currentIndex: Int
    public private(set) var isCompleted: Bool
    public private(set) var isLocked: Bool
    public private(set) var sessionEpoch: Int

    private let configuration: Configuration
    private var consumedPrefixBySegmentID: [String: [String]] = [:]
    private var unconsumedFinalizedTokens: [String] = []

    public init(sentences: [ScriptSentence], configuration: Configuration = .init()) {
        self.sentences = sentences
        self.configuration = configuration
        self.currentIndex = 0
        self.isCompleted = false
        self.isLocked = false
        self.sessionEpoch = 0
    }

    public func loadScript(_ script: String) {
        sentences = ScriptSegmenter.segment(script)
        currentIndex = 0
        isCompleted = false
        sessionEpoch += 1
        unconsumedFinalizedTokens.removeAll()
        consumedPrefixBySegmentID.removeAll()
    }

    public func setLocked(_ locked: Bool) {
        isLocked = locked
        sessionEpoch += 1
        unconsumedFinalizedTokens.removeAll()
    }

    public func stepNext() -> Int {
        sessionEpoch += 1
        unconsumedFinalizedTokens.removeAll()
        guard !sentences.isEmpty else {
            currentIndex = 0
            isCompleted = false
            return 0
        }
        if !isCompleted && currentIndex < sentences.count - 1 {
            currentIndex += 1
        }
        return currentIndex
    }

    public func stepPrevious() -> Int {
        sessionEpoch += 1
        unconsumedFinalizedTokens.removeAll()
        guard !sentences.isEmpty else {
            currentIndex = 0
            isCompleted = false
            return 0
        }
        isCompleted = false
        currentIndex = max(0, currentIndex - 1)
        return currentIndex
    }

    public func jumpTo(_ index: Int) -> Int {
        sessionEpoch += 1
        unconsumedFinalizedTokens.removeAll()
        guard !sentences.isEmpty else {
            currentIndex = 0
            isCompleted = false
            return 0
        }
        isCompleted = false
        currentIndex = min(max(0, index), sentences.count - 1)
        return currentIndex
    }

    public func resetToStart() {
        sessionEpoch += 1
        currentIndex = 0
        isCompleted = false
        unconsumedFinalizedTokens.removeAll()
        consumedPrefixBySegmentID.removeAll()
    }

    public func process(_ update: RecognitionUpdate, epoch: Int? = nil) -> MatchDecision {
        let initialIndex = currentIndex

        if isLocked || (epoch != nil && epoch != sessionEpoch) {
            return stayDecision(from: initialIndex, reason: .pausedOrLocked)
        }

        if sentences.isEmpty {
            return stayDecision(from: initialIndex, reason: .emptyScript)
        }

        if isCompleted {
            return MatchDecision(
                previousIndex: initialIndex,
                currentIndex: currentIndex,
                isCompleted: true,
                action: .stay(reason: .alreadyCompleted)
            )
        }

        let allTokens = SpokenTokenCanonicalizer.canonicalize(TextNormalizer.normalizeToTokens(update.text))
        let prefixAlignment = alignConsumedPrefix(segmentID: update.segmentID, tokens: allTokens)
        var consumedCountInAllTokens = prefixAlignment.consumedEndIndex
        var remainingDelta = Array(allTokens[consumedCountInAllTokens...])

        if remainingDelta.isEmpty {
            let reason: StayReason = prefixAlignment.hadConsumedPrefix ? .alreadyConsumedSegment : .insufficientInput
            return stayDecision(from: initialIndex, reason: reason)
        }

        var advances = 0
        var lastAdvanceKind: AdvanceKind?
        var finalStayReason: StayReason = .uncertainOrOffScript

        while advances < 2 && !isCompleted && !remainingDelta.isEmpty {
            let evalStream = unconsumedFinalizedTokens + remainingDelta
            let finalizedCount = unconsumedFinalizedTokens.count

            let currSentence = sentences[currentIndex]
            let currTokens = canonicalTokens(for: currSentence)
            let currScore = SequenceAligner.align(pattern: currTokens, stream: evalStream)

            let prevScore: SequenceAligner.AlignmentScore
            let prevTokens: [String]?
            if currentIndex > 0 {
                let prev = canonicalTokens(for: sentences[currentIndex - 1])
                prevTokens = prev
                prevScore = SequenceAligner.align(pattern: prev, stream: evalStream)
            } else {
                prevTokens = nil
                prevScore = .zero
            }

            let maxLookahead = min(currentIndex + max(0, configuration.lookaheadWindow), sentences.count - 1)
            var upcomingCandidates: [(index: Int, tokenCount: Int, score: SequenceAligner.AlignmentScore)] = []
            if currentIndex + 1 <= maxLookahead {
                for j in (currentIndex + 1)...maxLookahead {
                    let candidateTokens = canonicalTokens(for: sentences[j])
                    let score = SequenceAligner.align(pattern: candidateTokens, stream: evalStream)
                    upcomingCandidates.append((j, candidateTokens.count, score))
                }
            }
            let bestUpcomingCoverage = upcomingCandidates.map(\.score.coverage).max() ?? 0.0

            // 5. Repeat-previous suppression (only before any advance in this call)
            if advances == 0,
               let prev = prevTokens,
               prevScore.coverage >= 0.68,
               prevScore.matchedCount >= min(3, prev.count),
               prevScore.coverage > currScore.coverage + 0.15,
               prevScore.coverage > bestUpcomingCoverage + 0.15 {
                let consumedDelta = consumeStreamRange(
                    endIndex: prevScore.streamEndIndex,
                    finalizedCount: finalizedCount,
                    remainingDelta: &remainingDelta,
                    consumedCountInAllTokens: &consumedCountInAllTokens
                )
                if update.isFinal && !remainingDelta.isEmpty {
                    appendFinalizedTokens(remainingDelta)
                    consumedCountInAllTokens = allTokens.count
                    remainingDelta.removeAll()
                }
                if consumedCountInAllTokens > 0 {
                    consumedPrefixBySegmentID[update.segmentID] = Array(allTokens[0..<consumedCountInAllTokens])
                } else if consumedDelta == 0 && update.isFinal {
                    consumedPrefixBySegmentID[update.segmentID] = allTokens
                }
                return stayDecision(from: initialIndex, reason: .repeatedPreviousSentence)
            }

            // 6. Current sentence completion
            if isCurrentSentenceCompleted(
                tokenCount: currTokens.count,
                score: currScore,
                isFinal: update.isFinal
            ) {
                _ = consumeStreamRange(
                    endIndex: currScore.streamEndIndex,
                    finalizedCount: finalizedCount,
                    remainingDelta: &remainingDelta,
                    consumedCountInAllTokens: &consumedCountInAllTokens
                )
                unconsumedFinalizedTokens.removeAll()
                if consumedCountInAllTokens > 0 {
                    consumedPrefixBySegmentID[update.segmentID] = Array(allTokens[0..<consumedCountInAllTokens])
                }

                advances += 1
                lastAdvanceKind = .completedCurrent
                if currentIndex == sentences.count - 1 {
                    isCompleted = true
                    break
                } else {
                    currentIndex += 1
                    continue
                }
            }

            // 6.5. Next-sentence prefix transition when current sentence tail had an ASR miss
            if currentIndex + 1 < sentences.count,
               (currScore.coverage >= 0.45 || currScore.matchedCount >= 4) {
                let nextTokens = canonicalTokens(for: sentences[currentIndex + 1])
                if !nextTokens.isEmpty && (nextTokens.count >= 2 || update.isFinal) {
                    let prefixLen = min(4, nextTokens.count)
                    let nextPrefix = Array(nextTokens[0..<prefixLen])
                    let minAnchorOffset = max(1, min(2, currScore.matchedCount))
                    let searchStart = min(
                        evalStream.count,
                        max(currScore.streamStartIndex + minAnchorOffset, currScore.streamEndIndex - 1)
                    )
                    if searchStart < evalStream.count {
                        let tailSlice = Array(evalStream[searchStart...])
                        let prefixScore = SequenceAligner.align(pattern: nextPrefix, stream: tailSlice)
                        let absoluteStart = searchStart + prefixScore.streamStartIndex
                        let absoluteEnd = searchStart + prefixScore.streamEndIndex
                        let requiredMatches = min(3, nextTokens.count)
                        let nearEndOfStream = (evalStream.count - absoluteEnd) <= 3

                        if prefixScore.matchedCount >= requiredMatches,
                           prefixScore.coverage >= 0.75,
                           nearEndOfStream,
                           absoluteStart > currScore.streamStartIndex {
                            _ = consumeStreamRange(
                                endIndex: absoluteStart,
                                finalizedCount: finalizedCount,
                                remainingDelta: &remainingDelta,
                                consumedCountInAllTokens: &consumedCountInAllTokens
                            )
                            if consumedCountInAllTokens > 0 {
                                consumedPrefixBySegmentID[update.segmentID] = Array(allTokens[0..<consumedCountInAllTokens])
                            }

                            advances += 1
                            lastAdvanceKind = .completedCurrent
                            currentIndex += 1
                            continue
                        }
                    }
                }
            }

            // 7. Nearby lookahead jump
            let qualifyingJump = upcomingCandidates
                .filter { candidate in
                    let targetCount = candidate.tokenCount
                    let score = candidate.score
                    let hasEnoughEvidence = score.matchedCount >= 4
                        || (targetCount <= 3 && score.coverage >= 0.99 && update.isFinal)
                    let minCoverage = score.tailAnchorMatched ? 0.76 : 0.78
                    return hasEnoughEvidence
                        && score.coverage >= minCoverage
                        && score.coverage >= currScore.coverage + 0.20
                        && score.coverage >= prevScore.coverage + 0.20
                }
                .max { lhs, rhs in
                    if abs(lhs.score.coverage - rhs.score.coverage) > 1e-6 {
                        return lhs.score.coverage < rhs.score.coverage
                    }
                    if lhs.score.matchedCount != rhs.score.matchedCount {
                        return lhs.score.matchedCount < rhs.score.matchedCount
                    }
                    return lhs.index > rhs.index
                }

            if let jump = qualifyingJump {
                if jump.score.tailAnchorMatched && jump.score.coverage >= 0.76 {
                    _ = consumeStreamRange(
                        endIndex: jump.score.streamEndIndex,
                        finalizedCount: finalizedCount,
                        remainingDelta: &remainingDelta,
                        consumedCountInAllTokens: &consumedCountInAllTokens
                    )
                    unconsumedFinalizedTokens.removeAll()
                    if consumedCountInAllTokens > 0 {
                        consumedPrefixBySegmentID[update.segmentID] = Array(allTokens[0..<consumedCountInAllTokens])
                    }

                    advances += 1
                    lastAdvanceKind = .jumpedNearbyCompleted
                    if jump.index == sentences.count - 1 {
                        currentIndex = jump.index
                        isCompleted = true
                        break
                    } else {
                        currentIndex = jump.index + 1
                        continue
                    }
                } else {
                    // Started sentence jump.index: only consume tokens preceding jump.score.streamStartIndex
                    // so the already-spoken prefix of sentence jump.index remains available to finish it.
                    _ = consumeStreamRange(
                        endIndex: jump.score.streamStartIndex,
                        finalizedCount: finalizedCount,
                        remainingDelta: &remainingDelta,
                        consumedCountInAllTokens: &consumedCountInAllTokens
                    )
                    if update.isFinal && !remainingDelta.isEmpty {
                        appendFinalizedTokens(remainingDelta)
                        consumedCountInAllTokens = allTokens.count
                        remainingDelta.removeAll()
                    }
                    if consumedCountInAllTokens > 0 {
                        consumedPrefixBySegmentID[update.segmentID] = Array(allTokens[0..<consumedCountInAllTokens])
                    }

                    currentIndex = jump.index
                    advances += 1
                    lastAdvanceKind = .jumpedNearbyStarted
                    break
                }
            }

            // 8. Otherwise stay on current sentence
            finalStayReason = currScore.coverage >= 0.35 ? .awaitingSentenceEnd : .uncertainOrOffScript
            if update.isFinal && !remainingDelta.isEmpty {
                appendFinalizedTokens(remainingDelta)
                consumedCountInAllTokens = allTokens.count
                consumedPrefixBySegmentID[update.segmentID] = allTokens
                remainingDelta.removeAll()
            }
            break
        }

        if advances > 0 {
            // If the final utterance completed an advance and left uncompleted trailing tokens, keep them buffered.
            if update.isFinal && !isCompleted && !remainingDelta.isEmpty {
                appendFinalizedTokens(remainingDelta)
                consumedPrefixBySegmentID[update.segmentID] = allTokens
            }

            let action: MatchAction = isCompleted
                ? .completeScript
                : .advanceTo(index: currentIndex, kind: lastAdvanceKind ?? .completedCurrent)
            return MatchDecision(
                previousIndex: initialIndex,
                currentIndex: currentIndex,
                isCompleted: isCompleted,
                action: action
            )
        }

        return stayDecision(from: initialIndex, reason: finalStayReason)
    }

    // MARK: - Helpers

    private func stayDecision(from previousIndex: Int, reason: StayReason) -> MatchDecision {
        MatchDecision(
            previousIndex: previousIndex,
            currentIndex: currentIndex,
            isCompleted: isCompleted,
            action: .stay(reason: reason)
        )
    }

    private func canonicalTokens(for sentence: ScriptSentence) -> [String] {
        SpokenTokenCanonicalizer.canonicalize(sentence.normalizedTokens)
    }

    private func appendFinalizedTokens(_ tokens: [String]) {
        guard !tokens.isEmpty else { return }
        unconsumedFinalizedTokens.append(contentsOf: tokens)
        let currentSentenceCount = currentIndex < sentences.count ? canonicalTokens(for: sentences[currentIndex]).count : 0
        let maxBuffer = max(currentSentenceCount * 2 + 16, 48)
        if unconsumedFinalizedTokens.count > maxBuffer {
            unconsumedFinalizedTokens = Array(unconsumedFinalizedTokens.suffix(maxBuffer))
        }
    }

    private func consumeStreamRange(
        endIndex: Int,
        finalizedCount: Int,
        remainingDelta: inout [String],
        consumedCountInAllTokens: inout Int
    ) -> Int {
        let clampedEnd = max(0, endIndex)
        if clampedEnd >= finalizedCount {
            unconsumedFinalizedTokens.removeAll()
            let deltaConsumed = min(remainingDelta.count, clampedEnd - finalizedCount)
            if deltaConsumed > 0 {
                remainingDelta.removeFirst(deltaConsumed)
                consumedCountInAllTokens += deltaConsumed
            }
            return deltaConsumed
        } else {
            unconsumedFinalizedTokens.removeFirst(clampedEnd)
            return 0
        }
    }

    private struct PrefixAlignmentResult {
        let consumedEndIndex: Int
        let hadConsumedPrefix: Bool
    }

    private func alignConsumedPrefix(segmentID: String, tokens: [String]) -> PrefixAlignmentResult {
        guard let consumed = consumedPrefixBySegmentID[segmentID], !consumed.isEmpty else {
            return PrefixAlignmentResult(consumedEndIndex: 0, hadConsumedPrefix: false)
        }
        guard !tokens.isEmpty else {
            return PrefixAlignmentResult(consumedEndIndex: 0, hadConsumedPrefix: true)
        }

        let m = consumed.count
        let n = tokens.count
        let maxAllowedEdits = max(1, m / 5)

        var prevRow = [Int](0...n)
        var currRow = [Int](repeating: 0, count: n + 1)

        for i in 1...m {
            currRow[0] = i
            for j in 1...n {
                let cost = SequenceAligner.tokenSimilarity(consumed[i - 1], tokens[j - 1]) >= 0.80 ? 0 : 1
                currRow[j] = min(
                    prevRow[j] + 1,
                    currRow[j - 1] + 1,
                    prevRow[j - 1] + cost
                )
            }
            swap(&prevRow, &currRow)
        }

        var bestK = 0
        var bestDist = Int.max
        for k in 1...n {
            let d = prevRow[k]
            if d < bestDist {
                bestDist = d
                bestK = k
            }
        }

        let minMatchesRequired = max(1, (m + 1) / 2)
        let allowed = m == 1 ? 0 : min(maxAllowedEdits, m - minMatchesRequired)
        if bestK > 0 && bestDist <= allowed {
            return PrefixAlignmentResult(consumedEndIndex: bestK, hadConsumedPrefix: true)
        }

        consumedPrefixBySegmentID.removeValue(forKey: segmentID)
        return PrefixAlignmentResult(consumedEndIndex: 0, hadConsumedPrefix: false)
    }

    private func isCurrentSentenceCompleted(
        tokenCount n: Int,
        score: SequenceAligner.AlignmentScore,
        isFinal: Bool
    ) -> Bool {
        guard n > 0 else { return false }

        switch n {
        case 1:
            return isFinal && score.coverage >= 0.99
        case 2:
            let minCoverage = isFinal ? 0.85 : 0.95
            return score.tailAnchorMatched && score.coverage >= minCoverage
        case 3...4:
            let minCoverage = isFinal ? 0.68 : 0.74
            return score.tailAnchorMatched && score.coverage >= minCoverage
        default:
            let minCoverage = isFinal ? 0.58 : 0.66
            return score.tailAnchorMatched && score.coverage >= minCoverage
        }
    }
}
