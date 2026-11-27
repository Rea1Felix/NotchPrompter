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

public struct OverlayContextOptions: Equatable, Sendable, Codable {
    public var showPreviousContext: Bool
    public var showNextContext: Bool

    public init(showPreviousContext: Bool = true, showNextContext: Bool = true) {
        self.showPreviousContext = showPreviousContext
        self.showNextContext = showNextContext
    }
}

public enum OverlaySizeLimits {
    public static let minFontSize: CGFloat = 16
    public static let maxFontSize: CGFloat = 36
    public static let defaultFontSize: CGFloat = 22
    public static let fontStep: CGFloat = 2
    public static let minWidth: CGFloat = 460
    public static let maxWidth: CGFloat = 1180
    public static let defaultWidth: CGFloat = 740
    public static let minHeight: CGFloat = 120
    public static let maxHeight: CGFloat = 320
    public static let defaultHeight: CGFloat = 172
    public static let minPrimaryColumnWidth: CGFloat = 180
    public static let maxPrimaryColumnWidth: CGFloat = 720
    public static let defaultPrimaryColumnWidth: CGFloat = 360
    public static let minContextWingWidth: CGFloat = 92
    public static let defaultGlowBleed: CGFloat = 40
}

public struct GlowConfiguration: Equatable, Sendable, Codable {
    public static let defaultLevel: Double = 0.45
    public static let offThreshold: Double = 0.005

    public private(set) var level: Double
    public private(set) var isEnabled: Bool
    public private(set) var lastNonZeroLevel: Double

    public init(level: Double = GlowConfiguration.defaultLevel, isEnabled: Bool = true) {
        let safeLevel = level.isFinite ? min(max(level, 0.0), 1.0) : Self.defaultLevel
        if safeLevel <= Self.offThreshold {
            self.level = 0.0
            self.isEnabled = false
            self.lastNonZeroLevel = Self.defaultLevel
        } else {
            self.level = safeLevel
            self.isEnabled = isEnabled
            self.lastNonZeroLevel = safeLevel
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedLevel = try container.decodeIfPresent(Double.self, forKey: .level) ?? Self.defaultLevel
        let decodedEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        let decodedLast = try container.decodeIfPresent(Double.self, forKey: .lastNonZeroLevel) ?? Self.defaultLevel
        self.init(level: decodedLevel, isEnabled: decodedEnabled)
        if self.level <= Self.offThreshold, decodedLast.isFinite, decodedLast > Self.offThreshold {
            self.lastNonZeroLevel = min(decodedLast, 1.0)
        }
    }

    public var effectiveMultiplier: Double {
        isEnabled ? level : 0.0
    }

    public mutating func setLevel(_ newLevel: Double) {
        let clamped = newLevel.isFinite ? min(max(newLevel, 0.0), 1.0) : 0.0
        if clamped <= Self.offThreshold {
            level = 0.0
            isEnabled = false
        } else {
            level = clamped
            isEnabled = true
            lastNonZeroLevel = clamped
        }
    }

    public mutating func setEnabled(_ enabled: Bool) {
        if enabled {
            if level <= Self.offThreshold {
                level = lastNonZeroLevel > Self.offThreshold ? lastNonZeroLevel : Self.defaultLevel
            }
            isEnabled = true
        } else {
            if level > Self.offThreshold {
                lastNonZeroLevel = level
            }
            isEnabled = false
        }
    }

    public mutating func toggle() {
        setEnabled(!isEnabled)
    }
}

public struct OverlayAppearanceConfig: Equatable, Sendable, Codable {
    public var fontSize: CGFloat {
        didSet { fontSize = Self.clampFontSize(fontSize) }
    }

    public var panelWidth: CGFloat {
        didSet { panelWidth = Self.clampPanelWidth(panelWidth) }
    }

    public var panelHeight: CGFloat {
        didSet { panelHeight = Self.clampPanelHeight(panelHeight) }
    }

    public var primaryColumnWidth: CGFloat {
        didSet { primaryColumnWidth = Self.clampPrimaryColumnWidth(primaryColumnWidth) }
    }

    public var context: OverlayContextOptions
    public var glow: GlowConfiguration

    public init(
        fontSize: CGFloat = OverlaySizeLimits.defaultFontSize,
        panelWidth: CGFloat = OverlaySizeLimits.defaultWidth,
        panelHeight: CGFloat = OverlaySizeLimits.defaultHeight,
        primaryColumnWidth: CGFloat = OverlaySizeLimits.defaultPrimaryColumnWidth,
        context: OverlayContextOptions = OverlayContextOptions(),
        glow: GlowConfiguration = GlowConfiguration()
    ) {
        self.fontSize = Self.clampFontSize(fontSize)
        self.panelWidth = Self.clampPanelWidth(panelWidth)
        self.panelHeight = Self.clampPanelHeight(panelHeight)
        self.primaryColumnWidth = Self.clampPrimaryColumnWidth(primaryColumnWidth)
        self.context = context
        self.glow = glow
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            fontSize: try container.decodeIfPresent(CGFloat.self, forKey: .fontSize) ?? OverlaySizeLimits.defaultFontSize,
            panelWidth: try container.decodeIfPresent(CGFloat.self, forKey: .panelWidth) ?? OverlaySizeLimits.defaultWidth,
            panelHeight: try container.decodeIfPresent(CGFloat.self, forKey: .panelHeight) ?? OverlaySizeLimits.defaultHeight,
            primaryColumnWidth: try container.decodeIfPresent(CGFloat.self, forKey: .primaryColumnWidth) ?? OverlaySizeLimits.defaultPrimaryColumnWidth,
            context: try container.decodeIfPresent(OverlayContextOptions.self, forKey: .context) ?? OverlayContextOptions(),
            glow: try container.decodeIfPresent(GlowConfiguration.self, forKey: .glow) ?? GlowConfiguration()
        )
    }

    public mutating func increaseFontSize() {
        fontSize = Self.clampFontSize(fontSize + OverlaySizeLimits.fontStep)
    }

    public mutating func decreaseFontSize() {
        fontSize = Self.clampFontSize(fontSize - OverlaySizeLimits.fontStep)
    }

    private static func clampFontSize(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return OverlaySizeLimits.defaultFontSize }
        return min(max(value, OverlaySizeLimits.minFontSize), OverlaySizeLimits.maxFontSize)
    }

    private static func clampPanelWidth(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return OverlaySizeLimits.defaultWidth }
        return min(max(value, OverlaySizeLimits.minWidth), OverlaySizeLimits.maxWidth)
    }

    private static func clampPanelHeight(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return OverlaySizeLimits.defaultHeight }
        return min(max(value, OverlaySizeLimits.minHeight), OverlaySizeLimits.maxHeight)
    }

    private static func clampPrimaryColumnWidth(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return OverlaySizeLimits.defaultPrimaryColumnWidth }
        return min(max(value, OverlaySizeLimits.minPrimaryColumnWidth), OverlaySizeLimits.maxPrimaryColumnWidth)
    }
}

public struct ReadingContextSnapshot: Equatable, Sendable {
    public let safeIndex: Int
    public let displayNumber: Int
    public let totalCount: Int
    public let previousText: String
    public let hasPrevious: Bool
    public let currentText: String
    public let nextText: String
    public let hasNext: Bool
    public let isEmpty: Bool
    public let isCompleted: Bool
    public let progressFraction: Double

    public init(
        safeIndex: Int,
        displayNumber: Int,
        totalCount: Int,
        previousText: String,
        hasPrevious: Bool,
        currentText: String,
        nextText: String,
        hasNext: Bool,
        isEmpty: Bool,
        isCompleted: Bool,
        progressFraction: Double
    ) {
        self.safeIndex = safeIndex
        self.displayNumber = displayNumber
        self.totalCount = totalCount
        self.previousText = previousText
        self.hasPrevious = hasPrevious
        self.currentText = currentText
        self.nextText = nextText
        self.hasNext = hasNext
        self.isEmpty = isEmpty
        self.isCompleted = isCompleted
        self.progressFraction = progressFraction
    }

    public static func from(
        sentences: [ScriptSentence],
        currentIndex: Int,
        isCompleted: Bool
    ) -> ReadingContextSnapshot {
        guard !sentences.isEmpty else {
            return ReadingContextSnapshot(
                safeIndex: 0,
                displayNumber: 0,
                totalCount: 0,
                previousText: "—",
                hasPrevious: false,
                currentText: "",
                nextText: "",
                hasNext: false,
                isEmpty: true,
                isCompleted: false,
                progressFraction: 0.0
            )
        }

        let safeIndex = min(max(0, currentIndex), sentences.count - 1)
        let displayNumber = min(safeIndex + 1, sentences.count)
        let hasPrevious = safeIndex > 0
        let previousText = hasPrevious ? sentences[safeIndex - 1].text : "—"
        let currentText = sentences[safeIndex].text
        let hasNext = safeIndex + 1 < sentences.count
        let nextText = hasNext ? sentences[safeIndex + 1].text : "（最後一句）"
        let progressFraction = isCompleted
            ? 1.0
            : min(1.0, max(0.0, Double(displayNumber) / Double(sentences.count)))

        return ReadingContextSnapshot(
            safeIndex: safeIndex,
            displayNumber: displayNumber,
            totalCount: sentences.count,
            previousText: previousText,
            hasPrevious: hasPrevious,
            currentText: currentText,
            nextText: nextText,
            hasNext: hasNext,
            isEmpty: false,
            isCompleted: isCompleted,
            progressFraction: progressFraction
        )
    }
}

public struct OverlayColumnLayout: Equatable, Sendable {
    public let leadingEmptyWidth: CGFloat
    public let leftWingWidth: CGFloat
    public let centerWidth: CGFloat
    public let rightWingWidth: CGFloat
    public let trailingEmptyWidth: CGFloat

    public init(
        leadingEmptyWidth: CGFloat,
        leftWingWidth: CGFloat,
        centerWidth: CGFloat,
        rightWingWidth: CGFloat,
        trailingEmptyWidth: CGFloat
    ) {
        self.leadingEmptyWidth = leadingEmptyWidth
        self.leftWingWidth = leftWingWidth
        self.centerWidth = centerWidth
        self.rightWingWidth = rightWingWidth
        self.trailingEmptyWidth = trailingEmptyWidth
    }

    /// Computes horizontal widths for the primary reading column and optional left/right context wings,
    /// keeping the primary column anchored dead-center beneath the hardware camera notch to minimize
    /// horizontal eye movement whenever symmetrical space allows.
    public static func compute(
        stageWidth: CGFloat,
        preferredCenterWidth: CGFloat,
        showPreviousContext: Bool,
        showNextContext: Bool,
        dividerSlotWidth: CGFloat = 20.5,
        minWingWidth: CGFloat = OverlaySizeLimits.minContextWingWidth
    ) -> OverlayColumnLayout {
        let safeStage = max(180, stageWidth)
        let desiredCenter = min(
            max(preferredCenterWidth, OverlaySizeLimits.minPrimaryColumnWidth),
            OverlaySizeLimits.maxPrimaryColumnWidth
        )

        if showPreviousContext && showNextContext {
            let usable = max(140, safeStage - dividerSlotWidth * 2.0)
            let effectiveMinWing = min(minWingWidth, usable * 0.22)
            let maxCenter = max(110, usable - effectiveMinWing * 2.0)
            let minCenter = min(OverlaySizeLimits.minPrimaryColumnWidth, maxCenter)
            let center = min(max(desiredCenter, minCenter), maxCenter)
            let wing = max(0, (usable - center) * 0.5)
            return OverlayColumnLayout(
                leadingEmptyWidth: 0,
                leftWingWidth: wing,
                centerWidth: center,
                rightWingWidth: wing,
                trailingEmptyWidth: 0
            )
        } else if showPreviousContext {
            let usable = max(140, safeStage - dividerSlotWidth)
            let effectiveMinWing = min(minWingWidth, usable * 0.25)
            let maxCenter = max(110, usable - effectiveMinWing)
            let minCenter = min(OverlaySizeLimits.minPrimaryColumnWidth, maxCenter)
            let center = min(max(desiredCenter, minCenter), maxCenter)
            let idealHalfMargin = (safeStage - center) * 0.5
            let leftWing = max(effectiveMinWing, idealHalfMargin - dividerSlotWidth)
            let trailingEmpty = max(0, safeStage - leftWing - dividerSlotWidth - center)
            return OverlayColumnLayout(
                leadingEmptyWidth: 0,
                leftWingWidth: leftWing,
                centerWidth: center,
                rightWingWidth: 0,
                trailingEmptyWidth: trailingEmpty
            )
        } else if showNextContext {
            let usable = max(140, safeStage - dividerSlotWidth)
            let effectiveMinWing = min(minWingWidth, usable * 0.25)
            let maxCenter = max(110, usable - effectiveMinWing)
            let minCenter = min(OverlaySizeLimits.minPrimaryColumnWidth, maxCenter)
            let center = min(max(desiredCenter, minCenter), maxCenter)
            let idealHalfMargin = (safeStage - center) * 0.5
            let rightWing = max(effectiveMinWing, idealHalfMargin - dividerSlotWidth)
            let leadingEmpty = max(0, safeStage - rightWing - dividerSlotWidth - center)
            return OverlayColumnLayout(
                leadingEmptyWidth: leadingEmpty,
                leftWingWidth: 0,
                centerWidth: center,
                rightWingWidth: rightWing,
                trailingEmptyWidth: 0
            )
        } else {
            let center = min(safeStage, desiredCenter)
            let sideEmpty = max(0, (safeStage - center) * 0.5)
            return OverlayColumnLayout(
                leadingEmptyWidth: sideEmpty,
                leftWingWidth: 0,
                centerWidth: center,
                rightWingWidth: 0,
                trailingEmptyWidth: sideEmpty
            )
        }
    }
}
