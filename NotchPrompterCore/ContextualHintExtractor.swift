import Foundation

public enum ContextualHintExtractor {
    public static func extract(from sentences: [ScriptSentence], maxCount: Int = 100) -> [String] {
        guard maxCount > 0 else { return [] }
        var hints: [String] = []
        var seen = Set<String>()

        // Preserve original-cased ASCII technical terms first (e.g., SwiftUI, SpeechAnalyzer, WebRTC).
        for sentence in sentences {
            let parts = sentence.text.split { character in
                !(character.isASCII && (character.isLetter || character.isNumber || character == "-" || character == "_"))
            }
            for part in parts {
                let word = String(part)
                if word.count >= 2, seen.insert(word).inserted {
                    hints.append(word)
                    if hints.count >= maxCount {
                        return hints
                    }
                }
            }
        }

        for sentence in sentences {
            let trimmed = sentence.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, seen.insert(trimmed).inserted {
                hints.append(trimmed)
                if hints.count >= maxCount {
                    return hints
                }
            }
        }

        return hints
    }

    public static func sanitize(_ rawHints: [String], maxCount: Int = 100) -> [String] {
        guard maxCount > 0 else { return [] }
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
