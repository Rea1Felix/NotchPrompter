import Foundation

public enum SequenceAligner {
    public struct AlignmentScore: Equatable, Sendable {
        public let coverage: Double
        public let matchedCount: Int
        public let tailAnchorMatched: Bool
        public let streamStartIndex: Int
        public let streamEndIndex: Int

        public init(
            coverage: Double,
            matchedCount: Int,
            tailAnchorMatched: Bool,
            streamStartIndex: Int,
            streamEndIndex: Int
        ) {
            self.coverage = coverage
            self.matchedCount = matchedCount
            self.tailAnchorMatched = tailAnchorMatched
            self.streamStartIndex = streamStartIndex
            self.streamEndIndex = streamEndIndex
        }

        public static let zero = AlignmentScore(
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

    public static func align(pattern: [String], stream: [String]) -> AlignmentScore {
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

    public static func tokenSimilarity(_ lhs: String, _ rhs: String) -> Double {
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

    public static func boundedLevenshtein(_ lhs: String, _ rhs: String, maxDistance: Int) -> Int? {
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

    private static func computeTailAnchorMatched(matchedSim: [Double], coverage: Double) -> Bool {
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

    private static func canonicalDigit(for token: String) -> Character? {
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

    private static func isASCIIAlphanumericToken(_ token: String) -> Bool {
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
}
