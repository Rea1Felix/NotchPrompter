import Foundation

public enum SpokenTokenCanonicalizer {
    public static func canonicalize(_ tokens: [String]) -> [String] {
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

            if let parsed = parseCompoundEnglishNumber(
                expanded,
                startIndex: i,
                allowMultiplierMerge: result.isEmpty || !isPureASCIIDigits(result[result.count - 1])
            ) {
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
}
