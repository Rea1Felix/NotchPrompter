import Foundation
import CoreGraphics

public enum RecognitionLanguage: String, CaseIterable, Identifiable, Sendable, Codable {
    case traditionalChineseTW = "zh-TW"
    case englishUS = "en-US"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .traditionalChineseTW: return "繁體中文（台灣）"
        case .englishUS: return "英文（美國）"
        }
    }

    public var locale: Locale { Locale(identifier: rawValue) }
}

public struct ScriptSentence: Identifiable, Equatable, Sendable {
    public let index: Int
    public let text: String
    public let normalizedTokens: [String]
    public var id: Int { index }

    public init(index: Int, text: String, normalizedTokens: [String]) {
        self.index = index
        self.text = text
        self.normalizedTokens = normalizedTokens
    }
}

public struct RecognitionUpdate: Equatable, Sendable {
    public let segmentID: String
    public let text: String
    public let isFinal: Bool
    public let timestamp: TimeInterval

    public init(segmentID: String, text: String, isFinal: Bool, timestamp: TimeInterval = 0) {
        self.segmentID = segmentID
        self.text = text
        self.isFinal = isFinal
        self.timestamp = timestamp
    }
}

public enum MatchAction: Equatable, Sendable {
    case stay(reason: StayReason)
    case advanceTo(index: Int, kind: AdvanceKind)
    case completeScript
}

public enum StayReason: String, Equatable, Sendable {
    case pausedOrLocked
    case emptyScript
    case alreadyCompleted
    case insufficientInput
    case alreadyConsumedSegment
    case repeatedPreviousSentence
    case uncertainOrOffScript
    case awaitingSentenceEnd
}

public enum AdvanceKind: String, Equatable, Sendable {
    case completedCurrent
    case jumpedNearbyStarted
    case jumpedNearbyCompleted
}

public struct MatchDecision: Equatable, Sendable {
    public let previousIndex: Int
    public let currentIndex: Int
    public let isCompleted: Bool
    public let action: MatchAction

    public init(previousIndex: Int, currentIndex: Int, isCompleted: Bool, action: MatchAction) {
        self.previousIndex = previousIndex
        self.currentIndex = currentIndex
        self.isCompleted = isCompleted
        self.action = action
    }
}

public struct ScreenGeometry: Equatable, Sendable {
    public let frame: CGRect
    public let visibleFrame: CGRect
    public let safeAreaTopInset: CGFloat
    public let auxiliaryTopLeftArea: CGRect?
    public let auxiliaryTopRightArea: CGRect?
    public let isBuiltIn: Bool

    public init(
        frame: CGRect,
        visibleFrame: CGRect,
        safeAreaTopInset: CGFloat,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?,
        isBuiltIn: Bool
    ) {
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaTopInset = safeAreaTopInset
        self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = auxiliaryTopRightArea
        self.isBuiltIn = isBuiltIn
    }
}

public enum NotchDockMode: String, Equatable, Sendable {
    case dockedToNotch
    case detachedFloating
}

public struct ScriptMetrics: Equatable, Sendable {
    public let sentenceCount: Int
    public let characterCount: Int
    public let wordCount: Int
    public let estimatedSeconds: Int

    public init(sentenceCount: Int, characterCount: Int, wordCount: Int, estimatedSeconds: Int) {
        self.sentenceCount = sentenceCount
        self.characterCount = characterCount
        self.wordCount = wordCount
        self.estimatedSeconds = estimatedSeconds
    }

    public static func compute(from sentences: [ScriptSentence], language: RecognitionLanguage) -> ScriptMetrics {
        _ = language
        guard !sentences.isEmpty else {
            return ScriptMetrics(sentenceCount: 0, characterCount: 0, wordCount: 0, estimatedSeconds: 0)
        }

        var cjkCount = 0
        var wordCount = 0

        for sentence in sentences {
            var inASCIIWord = false
            for scalar in sentence.text.unicodeScalars {
                let value = scalar.value
                let isASCIIAlphaNum = (value >= 0x30 && value <= 0x39)
                    || (value >= 0x41 && value <= 0x5A)
                    || (value >= 0x61 && value <= 0x7A)
                if isASCIIAlphaNum {
                    if !inASCIIWord {
                        wordCount += 1
                        inASCIIWord = true
                    }
                } else {
                    inASCIIWord = false
                    if isCJKCharacter(scalar) {
                        cjkCount += 1
                    }
                }
            }
        }

        let estimated: Int
        if cjkCount == 0 && wordCount == 0 {
            estimated = 0
        } else {
            estimated = max(1, Int(ceil(Double(cjkCount) / 3.67 + Double(wordCount) / 2.33)))
        }

        return ScriptMetrics(
            sentenceCount: sentences.count,
            characterCount: cjkCount,
            wordCount: wordCount,
            estimatedSeconds: estimated
        )
    }

    public var formattedDuration: String {
        if estimatedSeconds == 0 {
            return "0 秒"
        }
        if estimatedSeconds < 60 {
            return "約 \(estimatedSeconds) 秒"
        }
        let minutes = estimatedSeconds / 60
        let remainder = estimatedSeconds % 60
        if remainder == 0 {
            return "約 \(minutes) 分鐘"
        }
        return "約 \(minutes) 分 \(remainder) 秒"
    }

    private static func isCJKCharacter(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        return (value >= 0x4E00 && value <= 0x9FFF)
            || (value >= 0x3400 && value <= 0x4DBF)
            || scalar.properties.isIdeographic
    }
}

public struct NotchMetrics: Equatable, Sendable {
    public let hasNotch: Bool
    public let notchWidth: CGFloat
    public let notchHeight: CGFloat
    public let notchCenterX: CGFloat

    public static let none = NotchMetrics(hasNotch: false, notchWidth: 0, notchHeight: 0, notchCenterX: 0)

    public init(hasNotch: Bool, notchWidth: CGFloat, notchHeight: CGFloat, notchCenterX: CGFloat) {
        self.hasNotch = hasNotch
        self.notchWidth = notchWidth
        self.notchHeight = notchHeight
        self.notchCenterX = notchCenterX
    }
}

public struct GlowBleedInsets: Equatable, Sendable {
    public let top: CGFloat
    public let left: CGFloat
    public let bottom: CGFloat
    public let right: CGFloat

    public static let zero = GlowBleedInsets(top: 0, left: 0, bottom: 0, right: 0)

    public init(top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    public func expand(_ visualFrame: CGRect) -> CGRect {
        CGRect(
            x: visualFrame.minX - left,
            y: visualFrame.minY - bottom,
            width: visualFrame.width + left + right,
            height: visualFrame.height + top + bottom
        )
    }

    public func inset(_ windowFrame: CGRect) -> CGRect {
        CGRect(
            x: windowFrame.minX + left,
            y: windowFrame.minY + bottom,
            width: max(0, windowFrame.width - left - right),
            height: max(0, windowFrame.height - top - bottom)
        )
    }
}

public struct FusedPanelPlacement: Equatable, Sendable {
    public let windowFrame: CGRect
    public let visualFrame: CGRect
    public let dockMode: NotchDockMode
    public let notchMetrics: NotchMetrics
    public let bleedInsets: GlowBleedInsets

    public init(
        windowFrame: CGRect,
        visualFrame: CGRect,
        dockMode: NotchDockMode,
        notchMetrics: NotchMetrics,
        bleedInsets: GlowBleedInsets
    ) {
        self.windowFrame = windowFrame
        self.visualFrame = visualFrame
        self.dockMode = dockMode
        self.notchMetrics = notchMetrics
        self.bleedInsets = bleedInsets
    }
}

