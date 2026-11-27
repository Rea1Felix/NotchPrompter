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
            return MatchDecision(
                previousIndex: initialIndex,
                currentIndex: currentIndex,
                isCompleted: isCompleted,
                action: .stay(reason: .pausedOrLocked)
            )
        }

        if sentences.isEmpty {
            return MatchDecision(
                previousIndex: initialIndex,
                currentIndex: currentIndex,
                isCompleted: isCompleted,
                action: .stay(reason: .emptyScript)
            )
        }

        if isCompleted {
            return MatchDecision(
                previousIndex: initialIndex,
                currentIndex: currentIndex,
                isCompleted: true,
                action: .stay(reason: .alreadyCompleted)
            )
        }

        let allTokens = Self.canonicalizeMatchingTokens(TextNormalizer.normalizeToTokens(update.text))
        let prefixAlignment = alignConsumedPrefix(segmentID: update.segmentID, tokens: allTokens)
        var consumedCountInAllTokens = prefixAlignment.consumedEndIndex
        var remainingDelta = Array(allTokens[consumedCountInAllTokens...])

        if remainingDelta.isEmpty {
            let reason: StayReason = prefixAlignment.hadConsumedPrefix ? .alreadyConsumedSegment : .insufficientInput
            return MatchDecision(
                previousIndex: initialIndex,
                currentIndex: currentIndex,
                isCompleted: isCompleted,
                action: .stay(reason: reason)
            )
        }

        var advances = 0
        var lastAdvanceKind: AdvanceKind?
        var finalStayReason: StayReason = .uncertainOrOffScript

        while advances < 2 && !isCompleted && !remainingDelta.isEmpty {
            let evalStream = unconsumedFinalizedTokens + remainingDelta
            let finalizedCount = unconsumedFinalizedTokens.count

            let currSentence = sentences[currentIndex]
            let currTokens = canonicalTokens(for: currSentence)
            let currScore = align(pattern: currTokens, stream: evalStream)

            let prevScore: AlignmentScore
            let prevTokens: [String]?
            if currentIndex > 0 {
                let prev = canonicalTokens(for: sentences[currentIndex - 1])
                prevTokens = prev
                prevScore = align(pattern: prev, stream: evalStream)
            } else {
                prevTokens = nil
                prevScore = .zero
            }

            let maxLookahead = min(currentIndex + max(0, configuration.lookaheadWindow), sentences.count - 1)
            var upcomingCandidates: [(index: Int, tokenCount: Int, score: AlignmentScore)] = []
            if currentIndex + 1 <= maxLookahead {
                for j in (currentIndex + 1)...maxLookahead {
                    let candidateTokens = canonicalTokens(for: sentences[j])
                    let score = align(pattern: candidateTokens, stream: evalStream)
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
                return MatchDecision(
                    previousIndex: initialIndex,
                    currentIndex: currentIndex,
                    isCompleted: isCompleted,
                    action: .stay(reason: .repeatedPreviousSentence)
                )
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
                        let prefixScore = align(pattern: nextPrefix, stream: tailSlice)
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

        return MatchDecision(
            previousIndex: initialIndex,
            currentIndex: currentIndex,
            isCompleted: isCompleted,
            action: .stay(reason: finalStayReason)
        )
    }

    // MARK: - Buffer & Watermark Helpers

    private func appendFinalizedTokens(_ tokens: [String]) {
        guard !tokens.isEmpty else { return }
        unconsumedFinalizedTokens.append(contentsOf: tokens)
        let currentSentenceCount = currentIndex < sentences.count ? canonicalTokens(for: sentences[currentIndex]).count : 0
        let maxBuffer = max(currentSentenceCount * 2 + 16, 48)
        if unconsumedFinalizedTokens.count > maxBuffer {
            unconsumedFinalizedTokens = Array(unconsumedFinalizedTokens.suffix(maxBuffer))
        }
    }

    private func canonicalTokens(for sentence: ScriptSentence) -> [String] {
        Self.canonicalizeMatchingTokens(sentence.normalizedTokens)
    }

    private static func canonicalizeMatchingTokens(_ tokens: [String]) -> [String] {
        guard !tokens.isEmpty else { return [] }

        // Pass 1: expand contractions and common English spoken forms.
        var expanded: [String] = []
        expanded.reserveCapacity(tokens.count + 4)

        var idx = 0
        while idx < tokens.count {
            let current = tokens[idx]
            if idx + 1 < tokens.count {
                let next = tokens[idx + 1]
                if let pairExpansion = twoTokenExpansion(current, next) {
                    expanded.append(contentsOf: pairExpansion)
                    idx += 2
                    continue
                }
            }
            if let singleExpansion = singleTokenExpansion(current) {
                expanded.append(contentsOf: singleExpansion)
            } else {
                expanded.append(current)
            }
            idx += 1
        }

        // Pass 2: convert English number words & ordinals to canonical Arabic digit strings,
        // merge multi-word numbers ("twenty eight" -> "28", "one hundred" -> "100"),
        // and strip spoken decimal "point" between numeric tokens ("one point five" -> "1", "5").
        var result: [String] = []
        result.reserveCapacity(expanded.count)

        var i = 0
        while i < expanded.count {
            let token = expanded[i]

            if token == "point",
               !result.isEmpty,
               isPureASCIIDigits(result[result.count - 1]),
               i + 1 < expanded.count,
               numericOrOrdinalToken(expanded[i + 1]) != nil {
                i += 1
                continue
            }

            if let ordinalDigit = ordinalNumberToken(token) {
                result.append(ordinalDigit)
                i += 1
                continue
            }

            // Merge comma-separated thousands like "2,000" -> ["2", "000"] into "2000".
            if isPureASCIIDigits(token),
               let headVal = Int(token),
               headVal >= 1 && headVal <= 999,
               i + 1 < expanded.count,
               expanded[i + 1] == "000",
               (result.isEmpty || !isPureASCIIDigits(result[result.count - 1])) {
                result.append("\(headVal * 1000)")
                i += 2
                continue
            }

            if let parsed = parseCompoundEnglishNumber(expanded, startIndex: i, allowMultiplierMerge: result.isEmpty || !isPureASCIIDigits(result[result.count - 1])) {
                result.append(parsed.value)
                i = parsed.nextIndex
                continue
            }

            result.append(token)
            i += 1
        }

        return result
    }

    private static func twoTokenExpansion(_ first: String, _ second: String) -> [String]? {
        switch (first, second) {
        case ("i", "m"): return ["i", "am"]
        case ("it", "s"): return ["it", "is"]
        case ("that", "s"): return ["that", "is"]
        case ("what", "s"): return ["what", "is"]
        case ("who", "s"): return ["who", "is"]
        case ("where", "s"): return ["where", "is"]
        case ("when", "s"): return ["when", "is"]
        case ("why", "s"): return ["why", "is"]
        case ("how", "s"): return ["how", "is"]
        case ("there", "s"): return ["there", "is"]
        case ("here", "s"): return ["here", "is"]
        case ("he", "s"): return ["he", "is"]
        case ("she", "s"): return ["she", "is"]
        case ("i", "ve"): return ["i", "have"]
        case ("you", "ve"): return ["you", "have"]
        case ("we", "ve"): return ["we", "have"]
        case ("they", "ve"): return ["they", "have"]
        case ("i", "d"): return ["i", "would"]
        case ("you", "d"): return ["you", "would"]
        case ("we", "d"): return ["we", "would"]
        case ("they", "d"): return ["they", "would"]
        case ("he", "d"): return ["he", "would"]
        case ("she", "d"): return ["she", "would"]
        case ("i", "ll"): return ["i", "will"]
        case ("you", "ll"): return ["you", "will"]
        case ("we", "ll"): return ["we", "will"]
        case ("they", "ll"): return ["they", "will"]
        case ("he", "ll"): return ["he", "will"]
        case ("she", "ll"): return ["she", "will"]
        case ("it", "ll"): return ["it", "will"]
        case ("that", "ll"): return ["that", "will"]
        case ("don", "t"): return ["do", "not"]
        case ("can", "t"): return ["can", "not"]
        case ("won", "t"): return ["will", "not"]
        case ("we", "re"): return ["we", "are"]
        case ("they", "re"): return ["they", "are"]
        case ("you", "re"): return ["you", "are"]
        case ("isn", "t"): return ["is", "not"]
        case ("doesn", "t"): return ["does", "not"]
        case ("didn", "t"): return ["did", "not"]
        case ("haven", "t"): return ["have", "not"]
        case ("hasn", "t"): return ["has", "not"]
        case ("hadn", "t"): return ["had", "not"]
        case ("aren", "t"): return ["are", "not"]
        case ("wasn", "t"): return ["was", "not"]
        case ("weren", "t"): return ["were", "not"]
        case ("wouldn", "t"): return ["would", "not"]
        case ("couldn", "t"): return ["could", "not"]
        case ("shouldn", "t"): return ["should", "not"]
        case ("mustn", "t"): return ["must", "not"]
        case ("let", "s"): return ["let", "us"]
        case ("per", "cent"): return ["percent"]
        case ("u", "s"): return ["us"]
        case ("u", "k"): return ["uk"]
        default: return nil
        }
    }

    private static func singleTokenExpansion(_ token: String) -> [String]? {
        switch token {
        case "cannot": return ["can", "not"]
        case "im": return ["i", "am"]
        case "ive": return ["i", "have"]
        case "thats": return ["that", "is"]
        case "whats": return ["what", "is"]
        case "theres": return ["there", "is"]
        case "heres": return ["here", "is"]
        case "dont": return ["do", "not"]
        case "cant": return ["can", "not"]
        case "wont": return ["will", "not"]
        case "theyre": return ["they", "are"]
        case "youre": return ["you", "are"]
        case "isnt": return ["is", "not"]
        case "doesnt": return ["does", "not"]
        case "didnt": return ["did", "not"]
        case "havent": return ["have", "not"]
        case "hasnt": return ["has", "not"]
        case "hadnt": return ["had", "not"]
        case "arent": return ["are", "not"]
        case "wasnt": return ["was", "not"]
        case "werent": return ["were", "not"]
        case "wouldnt": return ["would", "not"]
        case "couldnt": return ["could", "not"]
        case "shouldnt": return ["should", "not"]
        case "lets": return ["let", "us"]
        default: return nil
        }
    }

    private static func ordinalNumberToken(_ token: String) -> String? {
        switch token {
        case "first", "1st": return "1"
        case "second", "2nd": return "2"
        case "third", "3rd": return "3"
        case "fourth", "4th": return "4"
        case "fifth", "5th": return "5"
        default: return nil
        }
    }

    private static func englishOnesOrTeens(_ token: String) -> Int? {
        switch token {
        case "zero": return 0
        case "one": return 1
        case "two": return 2
        case "three": return 3
        case "four": return 4
        case "five": return 5
        case "six": return 6
        case "seven": return 7
        case "eight": return 8
        case "nine": return 9
        case "ten": return 10
        case "eleven": return 11
        case "twelve": return 12
        case "thirteen": return 13
        case "fourteen": return 14
        case "fifteen": return 15
        case "sixteen": return 16
        case "seventeen": return 17
        case "eighteen": return 18
        case "nineteen": return 19
        default: return nil
        }
    }

    private static func englishTens(_ token: String) -> Int? {
        switch token {
        case "twenty": return 20
        case "thirty": return 30
        case "forty": return 40
        case "fifty": return 50
        case "sixty": return 60
        case "seventy": return 70
        case "eighty": return 80
        case "ninety": return 90
        default: return nil
        }
    }

    private static func numericOrOrdinalToken(_ token: String) -> String? {
        if isPureASCIIDigits(token) { return token }
        if let ord = ordinalNumberToken(token) { return ord }
        if let v = englishOnesOrTeens(token) { return String(v) }
        if let v = englishTens(token) { return String(v) }
        if token == "hundred" { return "100" }
        if token == "thousand" { return "1000" }
        if token == "million" { return "1000000" }
        return nil
    }

    private static func isPureASCIIDigits(_ token: String) -> Bool {
        guard !token.isEmpty else { return false }
        for scalar in token.unicodeScalars {
            if scalar.value < 0x30 || scalar.value > 0x39 {
                return false
            }
        }
        return true
    }

    private static func parseCompoundEnglishNumber(
        _ tokens: [String],
        startIndex: Int,
        allowMultiplierMerge: Bool
    ) -> (value: String, nextIndex: Int)? {
        let first = tokens[startIndex]

        if first == "million" {
            return ("1000000", startIndex + 1)
        }
        if first == "thousand" {
            return ("1000", startIndex + 1)
        }

        guard let small = parseSubThousand(tokens, startIndex: startIndex) else {
            return nil
        }

        if allowMultiplierMerge,
           small.value >= 1 && small.value <= 999,
           small.nextIndex < tokens.count,
           tokens[small.nextIndex] == "thousand" {
            var afterThousand = small.nextIndex + 1
            var total = small.value * 1000
            if afterThousand < tokens.count && tokens[afterThousand] == "and",
               afterThousand + 1 < tokens.count,
               let tail = parseSubThousand(tokens, startIndex: afterThousand + 1) {
                total += tail.value
                afterThousand = tail.nextIndex
            } else if afterThousand < tokens.count,
                      let tail = parseSubThousand(tokens, startIndex: afterThousand) {
                total += tail.value
                afterThousand = tail.nextIndex
            }
            return (String(total), afterThousand)
        }

        return (String(small.value), small.nextIndex)
    }

    private static func parseSubThousand(
        _ tokens: [String],
        startIndex: Int
    ) -> (value: Int, nextIndex: Int)? {
        guard startIndex < tokens.count else { return nil }
        let first = tokens[startIndex]

        if first == "hundred" {
            var total = 100
            var idx = startIndex + 1
            if idx < tokens.count && tokens[idx] == "and",
               idx + 1 < tokens.count,
               let tail = parseUnderHundred(tokens, startIndex: idx + 1) {
                total += tail.value
                idx = tail.nextIndex
            } else if idx < tokens.count,
                      let tail = parseUnderHundred(tokens, startIndex: idx) {
                total += tail.value
                idx = tail.nextIndex
            }
            return (total, idx)
        }

        if let head = parseUnderHundred(tokens, startIndex: startIndex) {
            if head.value >= 1 && head.value <= 9,
               head.nextIndex < tokens.count,
               tokens[head.nextIndex] == "hundred" {
                var total = head.value * 100
                var idx = head.nextIndex + 1
                if idx < tokens.count && tokens[idx] == "and",
                   idx + 1 < tokens.count,
                   let tail = parseUnderHundred(tokens, startIndex: idx + 1) {
                    total += tail.value
                    idx = tail.nextIndex
                } else if idx < tokens.count,
                          let tail = parseUnderHundred(tokens, startIndex: idx) {
                    total += tail.value
                    idx = tail.nextIndex
                }
                return (total, idx)
            }
            return head
        }

        return nil
    }

    private static func parseUnderHundred(
        _ tokens: [String],
        startIndex: Int
    ) -> (value: Int, nextIndex: Int)? {
        guard startIndex < tokens.count else { return nil }
        let first = tokens[startIndex]

        if let tens = englishTens(first) {
            if startIndex + 1 < tokens.count,
               let ones = englishOnesOrTeens(tokens[startIndex + 1]),
               ones >= 1 && ones <= 9 {
                return (tens + ones, startIndex + 2)
            }
            return (tens, startIndex + 1)
        }

        if let val = englishOnesOrTeens(first) {
            return (val, startIndex + 1)
        }

        if isPureASCIIDigits(first), let numeric = Int(first), numeric >= 1 && numeric <= 999 {
            // Only return pure digits if followed by "hundred" or "thousand" so ordinary digits stay intact.
            if startIndex + 1 < tokens.count && (tokens[startIndex + 1] == "hundred" || tokens[startIndex + 1] == "thousand") {
                return (numeric, startIndex + 1)
            }
        }

        return nil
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

        // Levenshtein prefix alignment between consumed[0..<m] and tokens[0..<k]
        var prevRow = [Int](0...n)
        var currRow = [Int](repeating: 0, count: n + 1)

        for i in 1...m {
            currRow[0] = i
            for j in 1...n {
                let cost = tokenSimilarity(consumed[i - 1], tokens[j - 1]) >= 0.80 ? 0 : 1
                currRow[j] = min(
                    prevRow[j] + 1,
                    currRow[j - 1] + 1,
                    prevRow[j - 1] + cost
                )
            }
            swap(&prevRow, &currRow)
        }

        // Find best prefix length k >= 1 (or k == 0 only when m == 0) minimizing edit distance.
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

        // Unmatched consumed prefix (e.g., segmentID reused after session restart); treat as fresh segment.
        consumedPrefixBySegmentID.removeValue(forKey: segmentID)
        return PrefixAlignmentResult(consumedEndIndex: 0, hadConsumedPrefix: false)
    }

    // MARK: - Sentence Completion Thresholds

    private func isCurrentSentenceCompleted(
        tokenCount n: Int,
        score: AlignmentScore,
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

    // MARK: - Semi-Global Alignment

    private struct AlignmentScore {
        let coverage: Double
        let matchedCount: Int
        let tailAnchorMatched: Bool
        let streamStartIndex: Int
        let streamEndIndex: Int

        static let zero = AlignmentScore(
            coverage: 0.0,
            matchedCount: 0,
            tailAnchorMatched: false,
            streamStartIndex: 0,
            streamEndIndex: 0
        )
    }

    private enum BacktrackStep {
        case start
        case match(Double)
        case skipPattern
        case skipStream
    }

    private func align(pattern: [String], stream: [String]) -> AlignmentScore {
        let n = pattern.count
        let m = stream.count
        guard n > 0, m > 0 else { return .zero }

        let delPenalty = 0.15
        let insPenalty = 0.25

        var dp = [[Double]](repeating: [Double](repeating: 0.0, count: m + 1), count: n + 1)
        var back = [[BacktrackStep]](repeating: [BacktrackStep](repeating: .start, count: m + 1), count: n + 1)

        // Leading stream tokens can be skipped at zero cost.
        for j in 0...m {
            dp[0][j] = 0.0
            back[0][j] = .start
        }

        for i in 1...n {
            dp[i][0] = dp[i - 1][0] - delPenalty
            back[i][0] = .skipPattern

            for j in 1...m {
                var bestScore = dp[i - 1][j] - delPenalty
                var bestStep: BacktrackStep = .skipPattern

                let sim = tokenSimilarity(pattern[i - 1], stream[j - 1])
                if sim > 0 {
                    let matchScore = dp[i - 1][j - 1] + sim
                    if matchScore >= bestScore - 1e-9 {
                        bestScore = matchScore
                        bestStep = .match(sim)
                    }
                }

                // Only penalize/skip stream tokens mid-pattern so trailing tokens aren't swallowed.
                if i < n {
                    let skipStreamScore = dp[i][j - 1] - insPenalty
                    if skipStreamScore > bestScore + 1e-9 {
                        bestScore = skipStreamScore
                        bestStep = .skipStream
                    }
                }

                dp[i][j] = bestScore
                back[i][j] = bestStep
            }
        }

        var bestJ = 0
        var bestTotal = dp[n][0]
        if m >= 1 {
            for j in 1...m {
                if dp[n][j] > bestTotal + 1e-9 {
                    bestTotal = dp[n][j]
                    bestJ = j
                }
            }
        }

        var matchedSim = [Double](repeating: 0.0, count: n)
        var i = n
        var j = bestJ
        var firstMatchedStreamIndex: Int?
        var lastMatchedStreamEndIndex: Int?

        while i > 0 {
            switch back[i][j] {
            case .match(let sim):
                matchedSim[i - 1] = sim
                if lastMatchedStreamEndIndex == nil {
                    lastMatchedStreamEndIndex = j
                }
                firstMatchedStreamIndex = j - 1
                i -= 1
                j -= 1
            case .skipPattern:
                i -= 1
            case .skipStream:
                j -= 1
            case .start:
                i = 0
            }
        }

        var matchedScore = 0.0
        var matchedCount = 0
        for sim in matchedSim where sim > 0 {
            matchedScore += sim
            matchedCount += 1
        }

        guard matchedCount > 0 else { return .zero }

        let coverage = matchedScore / Double(n)
        let tailAnchorMatched = computeTailAnchorMatched(matchedSim: matchedSim, coverage: coverage)
        let startIndex = firstMatchedStreamIndex ?? 0
        let endIndex = lastMatchedStreamEndIndex ?? bestJ

        return AlignmentScore(
            coverage: coverage,
            matchedCount: matchedCount,
            tailAnchorMatched: tailAnchorMatched,
            streamStartIndex: startIndex,
            streamEndIndex: endIndex
        )
    }

    private func computeTailAnchorMatched(matchedSim: [Double], coverage: Double) -> Bool {
        let n = matchedSim.count
        guard n > 0 else { return false }
        if n <= 2 {
            return matchedSim[n - 1] > 0
        }

        let tailSize: Int
        let requiredTailMatches: Int
        if n >= 8 {
            tailSize = min(4, max(2, n / 3))
            if n >= 12 && coverage >= 0.72 {
                requiredTailMatches = 1
            } else {
                requiredTailMatches = max(1, tailSize - 2)
            }
        } else {
            tailSize = min(3, max(1, n / 3))
            requiredTailMatches = max(1, tailSize - 1)
        }

        var tailMatches = 0
        for idx in (n - tailSize)..<n {
            if matchedSim[idx] > 0 {
                tailMatches += 1
            }
        }
        return tailMatches >= requiredTailMatches
    }

    // MARK: - Token Similarity

    private func tokenSimilarity(_ lhs: String, _ rhs: String) -> Double {
        if lhs == rhs {
            return 1.0
        }

        if let leftDigit = canonicalDigit(for: lhs), let rightDigit = canonicalDigit(for: rhs), leftDigit == rightDigit {
            return 0.95
        }

        guard isASCIIAlphanumericToken(lhs), isASCIIAlphanumericToken(rhs) else {
            return 0.0
        }

        let minLen = min(lhs.count, rhs.count)
        guard minLen >= 5 else { return 0.0 }

        let maxAllowedDistance = minLen >= 8 ? 2 : 1
        let distance = boundedLevenshtein(lhs, rhs, maxDistance: maxAllowedDistance)
        guard let distance else { return 0.0 }

        if distance <= 1 {
            return 0.85
        }
        if distance <= 2 && minLen >= 8 {
            return 0.80
        }
        return 0.0
    }

    private func canonicalDigit(for token: String) -> Character? {
        switch token {
        case "0", "零", "〇": return "0"
        case "1", "一": return "1"
        case "2", "二", "兩", "两": return "2"
        case "3", "三": return "3"
        case "4", "四": return "4"
        case "5", "五": return "5"
        case "6", "六": return "6"
        case "7", "七": return "7"
        case "8", "八": return "8"
        case "9", "九": return "9"
        default: return nil
        }
    }

    private func isASCIIAlphanumericToken(_ token: String) -> Bool {
        guard !token.isEmpty else { return false }
        for scalar in token.unicodeScalars {
            let v = scalar.value
            let isLower = v >= 0x61 && v <= 0x7A
            let isUpper = v >= 0x41 && v <= 0x5A
            let isDigit = v >= 0x30 && v <= 0x39
            if !(isLower || isUpper || isDigit) {
                return false
            }
        }
        return true
    }

    private func boundedLevenshtein(_ lhs: String, _ rhs: String, maxDistance: Int) -> Int? {
        let a = Array(lhs.unicodeScalars)
        let b = Array(rhs.unicodeScalars)
        let n = a.count
        let m = b.count
        if abs(n - m) > maxDistance { return nil }
        if n == 0 { return m <= maxDistance ? m : nil }
        if m == 0 { return n <= maxDistance ? n : nil }

        var prev = [Int](0...m)
        var curr = [Int](repeating: 0, count: m + 1)

        for i in 1...n {
            curr[0] = i
            var rowMin = curr[0]
            for j in 1...m {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                let val = min(
                    prev[j] + 1,
                    curr[j - 1] + 1,
                    prev[j - 1] + cost
                )
                curr[j] = val
                if val < rowMin {
                    rowMin = val
                }
            }
            if rowMin > maxDistance {
                return nil
            }
            swap(&prev, &curr)
        }

        return prev[m] <= maxDistance ? prev[m] : nil
    }
}
