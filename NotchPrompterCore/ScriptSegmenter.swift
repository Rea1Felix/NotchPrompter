import Foundation

public enum ScriptSegmenter {
    private static let sentenceEnders: Set<Character> = ["。", "！", "？", "；", ".", "!", "?", ";"]
    private static let trailingClosers: Set<Character> = [
        "」", "』", "”", "’", "\"", ")", "）", "》", "]", "'", "】", "〉"
    ]
    private static let abbreviations: Set<String> = [
        "dr", "mr", "mrs", "ms", "prof", "sr", "jr", "vs", "etc",
        "e.g", "i.e", "u.s", "u.k"
    ]
    private static let multiDotPrefixes: Set<String> = ["e.g", "i.e", "u.s", "u.k"]

    public static func segment(_ script: String) -> [ScriptSentence] {
        guard !script.isEmpty else { return [] }

        let chars = Array(script)
        var sentences: [ScriptSentence] = []
        var buffer = String()
        var index = 0

        func emitCurrentBuffer() {
            let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            buffer.removeAll(keepingCapacity: true)
            guard !trimmed.isEmpty else { return }

            let tokens = TextNormalizer.normalizeToTokens(trimmed)
            guard !tokens.isEmpty else { return }

            sentences.append(
                ScriptSentence(
                    index: sentences.count,
                    text: trimmed,
                    normalizedTokens: tokens
                )
            )
        }

        while index < chars.count {
            let ch = chars[index]

            if ch.isNewline {
                emitCurrentBuffer()
                index += 1
                continue
            }

            if sentenceEnders.contains(ch) {
                if ch == "." && shouldNotSplitAtPeriod(chars: chars, index: index) {
                    buffer.append(ch)
                    index += 1
                    continue
                }

                buffer.append(ch)
                index += 1

                while index < chars.count && sentenceEnders.contains(chars[index]) {
                    buffer.append(chars[index])
                    index += 1
                }
                while index < chars.count && trailingClosers.contains(chars[index]) {
                    buffer.append(chars[index])
                    index += 1
                }

                emitCurrentBuffer()
                continue
            }

            buffer.append(ch)
            index += 1
        }

        emitCurrentBuffer()
        return sentences
    }

    private static func shouldNotSplitAtPeriod(chars: [Character], index: Int) -> Bool {
        // Keep decimal numbers and version identifiers intact (e.g., 3.14, 26.0, v2.1).
        if index > 0 && index + 1 < chars.count {
            if isASCIIDigit(chars[index - 1]) && isASCIIDigit(chars[index + 1]) {
                return true
            }
        }

        // Handle the inner dot of multi-dot abbreviations like e.g., i.e., U.S., U.K.
        if index >= 1 && index + 2 < chars.count {
            let prev = chars[index - 1]
            let next = chars[index + 1]
            let afterNext = chars[index + 2]
            if isASCIIAlpha(prev) && isASCIIAlpha(next) && afterNext == "." {
                let hasLeftBoundary = index - 1 == 0 || !isASCIIAlphanumeric(chars[index - 2])
                if hasLeftBoundary {
                    let candidate = String([prev, ".", next]).lowercased()
                    if multiDotPrefixes.contains(candidate) {
                        return true
                    }
                }
            }
        }

        // Handle single-dot and final-dot abbreviations (Dr., Mr., etc., U.S., e.g.).
        var start = index
        while start > 0 {
            let ch = chars[start - 1]
            if isASCIIAlpha(ch) || ch == "." {
                start -= 1
            } else {
                break
            }
        }

        if start < index {
            let hasLeftBoundary = start == 0 || !isASCIIAlphanumeric(chars[start - 1])
            if hasLeftBoundary {
                let candidate = String(chars[start..<index]).lowercased()
                if abbreviations.contains(candidate) {
                    return true
                }
            }
        }

        return false
    }

    private static func isASCIIDigit(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        return scalar.value >= 0x30 && scalar.value <= 0x39
    }

    private static func isASCIIAlpha(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return false }
        return (scalar.value >= 0x41 && scalar.value <= 0x5A) || (scalar.value >= 0x61 && scalar.value <= 0x7A)
    }

    private static func isASCIIAlphanumeric(_ ch: Character) -> Bool {
        isASCIIAlpha(ch) || isASCIIDigit(ch)
    }
}
