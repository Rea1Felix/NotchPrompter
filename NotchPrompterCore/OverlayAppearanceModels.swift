import Foundation
import CoreGraphics

public struct OverlayContextOptions: Equatable, Sendable, Codable {
    public var showPreviousContext: Bool
    public var showNextContext: Bool

    public init(showPreviousContext: Bool = true, showNextContext: Bool = true) {
        self.showPreviousContext = showPreviousContext
        self.showNextContext = showNextContext
    }
}

public enum OverlayOverflowMode: String, CaseIterable, Identifiable, Equatable, Sendable, Codable {
    case autoExpandHeight
    case autoFitText

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .autoExpandHeight: return "自動增高"
        case .autoFitText: return "固定縮字"
        }
    }

    public var helpText: String {
        switch self {
        case .autoExpandHeight:
            return "當單句過長時自動向下延伸視窗高度，完整顯示文字並維持頂部貼齊瀏海"
        case .autoFitText:
            return "固定於設定的視窗高度，長句時自動縮小字級以完整顯示"
        }
    }
}

public enum OverlaySizeLimits {
    public static let minFontSize: CGFloat = 10
    public static let maxFontSize: CGFloat = 36
    public static let defaultFontSize: CGFloat = 22
    public static let fontStep: CGFloat = 2
    public static let minWidth: CGFloat = 460
    public static let maxWidth: CGFloat = 1180
    public static let defaultWidth: CGFloat = 740
    public static let minHeight: CGFloat = 120
    public static let maxHeight: CGFloat = 320
    public static let maxAutoExpandedHeight: CGFloat = 520
    public static let defaultHeight: CGFloat = 172
    public static let minPrimaryColumnWidth: CGFloat = 180
    public static let maxPrimaryColumnWidth: CGFloat = 720
    public static let defaultPrimaryColumnWidth: CGFloat = 360
    public static let minContextWingWidth: CGFloat = 92
    public static let defaultGlowBleed: CGFloat = 40
    public static let minBackgroundOpacity: Double = 0.20
    public static let maxBackgroundOpacity: Double = 1.0
    public static let defaultBackgroundOpacity: Double = 1.0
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
    public var overflowMode: OverlayOverflowMode

    public var backgroundOpacity: Double {
        didSet { backgroundOpacity = Self.clampBackgroundOpacity(backgroundOpacity) }
    }

    public init(
        fontSize: CGFloat = OverlaySizeLimits.defaultFontSize,
        panelWidth: CGFloat = OverlaySizeLimits.defaultWidth,
        panelHeight: CGFloat = OverlaySizeLimits.defaultHeight,
        primaryColumnWidth: CGFloat = OverlaySizeLimits.defaultPrimaryColumnWidth,
        context: OverlayContextOptions = OverlayContextOptions(),
        glow: GlowConfiguration = GlowConfiguration(),
        overflowMode: OverlayOverflowMode = .autoExpandHeight,
        backgroundOpacity: Double = OverlaySizeLimits.defaultBackgroundOpacity
    ) {
        self.fontSize = Self.clampFontSize(fontSize)
        self.panelWidth = Self.clampPanelWidth(panelWidth)
        self.panelHeight = Self.clampPanelHeight(panelHeight)
        self.primaryColumnWidth = Self.clampPrimaryColumnWidth(primaryColumnWidth)
        self.context = context
        self.glow = glow
        self.overflowMode = overflowMode
        self.backgroundOpacity = Self.clampBackgroundOpacity(backgroundOpacity)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            fontSize: try container.decodeIfPresent(CGFloat.self, forKey: .fontSize) ?? OverlaySizeLimits.defaultFontSize,
            panelWidth: try container.decodeIfPresent(CGFloat.self, forKey: .panelWidth) ?? OverlaySizeLimits.defaultWidth,
            panelHeight: try container.decodeIfPresent(CGFloat.self, forKey: .panelHeight) ?? OverlaySizeLimits.defaultHeight,
            primaryColumnWidth: try container.decodeIfPresent(CGFloat.self, forKey: .primaryColumnWidth) ?? OverlaySizeLimits.defaultPrimaryColumnWidth,
            context: try container.decodeIfPresent(OverlayContextOptions.self, forKey: .context) ?? OverlayContextOptions(),
            glow: try container.decodeIfPresent(GlowConfiguration.self, forKey: .glow) ?? GlowConfiguration(),
            overflowMode: try container.decodeIfPresent(OverlayOverflowMode.self, forKey: .overflowMode) ?? .autoExpandHeight,
            backgroundOpacity: try container.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? OverlaySizeLimits.defaultBackgroundOpacity
        )
    }

    public mutating func increaseFontSize() {
        fontSize = Self.clampFontSize(fontSize + OverlaySizeLimits.fontStep)
    }

    public mutating func decreaseFontSize() {
        fontSize = Self.clampFontSize(fontSize - OverlaySizeLimits.fontStep)
    }

    public static func clampBackgroundOpacity(_ value: Double) -> Double {
        guard value.isFinite else { return OverlaySizeLimits.defaultBackgroundOpacity }
        return min(max(value, OverlaySizeLimits.minBackgroundOpacity), OverlaySizeLimits.maxBackgroundOpacity)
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
