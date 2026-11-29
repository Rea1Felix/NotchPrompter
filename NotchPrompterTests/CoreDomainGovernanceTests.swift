import XCTest
import CoreGraphics
import NotchPrompterCore

final class CoreDomainGovernanceTests: XCTestCase {
    func testGlowConfigurationStateMachineAndClamping() {
        var glow = GlowConfiguration()
        XCTAssertEqual(glow.level, 0.45, accuracy: 0.0001)
        XCTAssertTrue(glow.isEnabled)
        XCTAssertEqual(glow.effectiveMultiplier, 0.45, accuracy: 0.0001)

        // Toggling off remembers last non-zero level and exposes 0 effective multiplier
        glow.setEnabled(false)
        XCTAssertFalse(glow.isEnabled)
        XCTAssertEqual(glow.effectiveMultiplier, 0.0, accuracy: 0.0001)
        XCTAssertEqual(glow.lastNonZeroLevel, 0.45, accuracy: 0.0001)

        // Toggling back on restores remembered level
        glow.toggle()
        XCTAssertTrue(glow.isEnabled)
        XCTAssertEqual(glow.effectiveMultiplier, 0.45, accuracy: 0.0001)

        // Setting level > 1.0 clamps to 1.0 and updates lastNonZeroLevel
        glow.setLevel(1.8)
        XCTAssertEqual(glow.level, 1.0, accuracy: 0.0001)
        XCTAssertEqual(glow.lastNonZeroLevel, 1.0, accuracy: 0.0001)
        XCTAssertTrue(glow.isEnabled)

        // Setting level <= offThreshold disables glow while remembering prior non-zero level
        glow.setLevel(0.004)
        XCTAssertEqual(glow.level, 0.0, accuracy: 0.0001)
        XCTAssertFalse(glow.isEnabled)
        XCTAssertEqual(glow.effectiveMultiplier, 0.0, accuracy: 0.0001)
        XCTAssertEqual(glow.lastNonZeroLevel, 1.0, accuracy: 0.0001)

        // Re-enabling from 0 restores 1.0
        glow.setEnabled(true)
        XCTAssertTrue(glow.isEnabled)
        XCTAssertEqual(glow.level, 1.0, accuracy: 0.0001)

        // Initializing with <= offThreshold defaults lastNonZeroLevel to 0.45
        var zeroInit = GlowConfiguration(level: 0.0, isEnabled: true)
        XCTAssertFalse(zeroInit.isEnabled)
        XCTAssertEqual(zeroInit.level, 0.0, accuracy: 0.0001)
        XCTAssertEqual(zeroInit.lastNonZeroLevel, GlowConfiguration.defaultLevel, accuracy: 0.0001)
        zeroInit.setEnabled(true)
        XCTAssertEqual(zeroInit.level, GlowConfiguration.defaultLevel, accuracy: 0.0001)
    }

    func testOverlayAppearanceConfigClampingAndFontStepping() throws {
        XCTAssertEqual(OverlaySizeLimits.minFontSize, 10)
        XCTAssertEqual(OverlaySizeLimits.maxFontSize, 36)
        XCTAssertEqual(OverlaySizeLimits.maxAutoExpandedHeight, 520)
        XCTAssertGreaterThanOrEqual(OverlaySizeLimits.maxAutoExpandedHeight, OverlaySizeLimits.maxHeight)

        for preservedSize in [10, 12, 14] as [CGFloat] {
            let sample = OverlayAppearanceConfig(fontSize: preservedSize)
            XCTAssertEqual(sample.fontSize, preservedSize)
        }

        var config = OverlayAppearanceConfig(
            fontSize: 99,
            panelWidth: 100,
            panelHeight: 999,
            primaryColumnWidth: 50
        )
        XCTAssertEqual(config.fontSize, 36)
        XCTAssertEqual(config.fontSize, OverlaySizeLimits.maxFontSize)
        XCTAssertEqual(config.panelWidth, OverlaySizeLimits.minWidth)
        XCTAssertEqual(config.panelHeight, OverlaySizeLimits.maxHeight)
        XCTAssertEqual(config.primaryColumnWidth, OverlaySizeLimits.minPrimaryColumnWidth)
        XCTAssertEqual(config.overflowMode, .autoExpandHeight)

        config.increaseFontSize()
        XCTAssertEqual(config.fontSize, OverlaySizeLimits.maxFontSize)
        config.decreaseFontSize()
        XCTAssertEqual(config.fontSize, OverlaySizeLimits.maxFontSize - OverlaySizeLimits.fontStep)

        config.fontSize = 4
        config.panelWidth = 5000
        config.panelHeight = 10
        config.primaryColumnWidth = 2000
        XCTAssertEqual(config.fontSize, 10)
        XCTAssertEqual(config.fontSize, OverlaySizeLimits.minFontSize)
        XCTAssertEqual(config.panelWidth, OverlaySizeLimits.maxWidth)
        XCTAssertEqual(config.panelHeight, OverlaySizeLimits.minHeight)
        XCTAssertEqual(config.primaryColumnWidth, OverlaySizeLimits.maxPrimaryColumnWidth)

        config.decreaseFontSize()
        XCTAssertEqual(config.fontSize, 10)

        for mode in OverlayOverflowMode.allCases {
            config.overflowMode = mode
            let encoded = try JSONEncoder().encode(config)
            let decoded = try JSONDecoder().decode(OverlayAppearanceConfig.self, from: encoded)
            XCTAssertEqual(decoded, config)
            XCTAssertEqual(decoded.overflowMode, mode)
        }

        let legacyJSON = """
        {
          "fontSize": 14,
          "panelWidth": 740,
          "panelHeight": 172,
          "primaryColumnWidth": 360,
          "context": { "showPreviousContext": true, "showNextContext": false },
          "glow": { "level": 0.45, "isEnabled": true, "lastNonZeroLevel": 0.45 }
        }
        """.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OverlayAppearanceConfig.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.overflowMode, .autoExpandHeight)
        XCTAssertEqual(decodedLegacy.backgroundOpacity, 1.0, accuracy: 0.0001)
        XCTAssertEqual(decodedLegacy.fontSize, 14)
        XCTAssertFalse(decodedLegacy.context.showNextContext)
    }

    func testBackgroundOpacityLimitsClampingAndCodable() throws {
        XCTAssertEqual(OverlaySizeLimits.minBackgroundOpacity, 0.20, accuracy: 0.0001)
        XCTAssertEqual(OverlaySizeLimits.maxBackgroundOpacity, 1.0, accuracy: 0.0001)
        XCTAssertEqual(OverlaySizeLimits.defaultBackgroundOpacity, 1.0, accuracy: 0.0001)

        var config = OverlayAppearanceConfig()
        XCTAssertEqual(config.backgroundOpacity, 1.0, accuracy: 0.0001)

        config.backgroundOpacity = 0.0
        XCTAssertEqual(config.backgroundOpacity, 0.20, accuracy: 0.0001)

        config.backgroundOpacity = 1.8
        XCTAssertEqual(config.backgroundOpacity, 1.0, accuracy: 0.0001)

        config.backgroundOpacity = .nan
        XCTAssertEqual(config.backgroundOpacity, 1.0, accuracy: 0.0001)

        config.backgroundOpacity = .infinity
        XCTAssertEqual(config.backgroundOpacity, 1.0, accuracy: 0.0001)

        XCTAssertEqual(OverlayAppearanceConfig(backgroundOpacity: 0.0).backgroundOpacity, 0.20, accuracy: 0.0001)
        XCTAssertEqual(OverlayAppearanceConfig(backgroundOpacity: 1.8).backgroundOpacity, 1.0, accuracy: 0.0001)
        XCTAssertEqual(OverlayAppearanceConfig(backgroundOpacity: .nan).backgroundOpacity, 1.0, accuracy: 0.0001)

        config.backgroundOpacity = 0.65
        let encoded = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(OverlayAppearanceConfig.self, from: encoded)
        XCTAssertEqual(decoded.backgroundOpacity, 0.65, accuracy: 0.0001)

        let legacyMinimalJSON = "{}".data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(OverlayAppearanceConfig.self, from: legacyMinimalJSON)
        XCTAssertEqual(legacyDecoded.backgroundOpacity, 1.0, accuracy: 0.0001)
    }

    func testReadingContextSnapshotAcrossLifecycle() {
        let empty = ReadingContextSnapshot.from(sentences: [], currentIndex: 0, isCompleted: false)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(empty.displayNumber, 0)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertEqual(empty.previousText, "—")
        XCTAssertEqual(empty.currentText, "")
        XCTAssertEqual(empty.nextText, "")
        XCTAssertEqual(empty.progressFraction, 0.0, accuracy: 0.0001)

        let sentences = ScriptSegmenter.segment("第一句。第二句。第三句。")

        let first = ReadingContextSnapshot.from(sentences: sentences, currentIndex: 0, isCompleted: false)
        XCTAssertEqual(first.safeIndex, 0)
        XCTAssertEqual(first.displayNumber, 1)
        XCTAssertEqual(first.totalCount, 3)
        XCTAssertFalse(first.hasPrevious)
        XCTAssertEqual(first.previousText, "—")
        XCTAssertEqual(first.currentText, "第一句。")
        XCTAssertTrue(first.hasNext)
        XCTAssertEqual(first.nextText, "第二句。")
        XCTAssertEqual(first.progressFraction, 1.0 / 3.0, accuracy: 0.0001)

        let middle = ReadingContextSnapshot.from(sentences: sentences, currentIndex: 1, isCompleted: false)
        XCTAssertEqual(middle.displayNumber, 2)
        XCTAssertTrue(middle.hasPrevious)
        XCTAssertEqual(middle.previousText, "第一句。")
        XCTAssertEqual(middle.currentText, "第二句。")
        XCTAssertTrue(middle.hasNext)
        XCTAssertEqual(middle.nextText, "第三句。")

        let last = ReadingContextSnapshot.from(sentences: sentences, currentIndex: 99, isCompleted: false)
        XCTAssertEqual(last.safeIndex, 2)
        XCTAssertEqual(last.displayNumber, 3)
        XCTAssertFalse(last.hasNext)
        XCTAssertEqual(last.nextText, "（最後一句）")
        XCTAssertEqual(last.progressFraction, 1.0, accuracy: 0.0001)

        let completed = ReadingContextSnapshot.from(sentences: sentences, currentIndex: 1, isCompleted: true)
        XCTAssertTrue(completed.isCompleted)
        XCTAssertEqual(completed.progressFraction, 1.0, accuracy: 0.0001)
    }

    func testSpokenTokenCanonicalizerContractionsAndNumbers() {
        let contractionInput = TextNormalizer.normalizeToTokens("I'm sure it's fine, we're ready, don't stop, 65 per cent in the U.S.")
        XCTAssertEqual(
            SpokenTokenCanonicalizer.canonicalize(contractionInput),
            ["i", "am", "sure", "it", "is", "fine", "we", "are", "ready", "do", "not", "stop", "65", "percent", "in", "the", "us"]
        )

        let numbersInput = TextNormalizer.normalizeToTokens("twenty eight years, two hundred and fifty demos, one point five million dollars, 2,000 clients, two thousand twenty two")
        XCTAssertEqual(
            SpokenTokenCanonicalizer.canonicalize(numbersInput),
            ["28", "years", "250", "demos", "1", "5", "1000000", "dollars", "2000", "clients", "2022"]
        )
    }

    func testSequenceAlignerMatchingAndSimilarity() {
        XCTAssertEqual(SequenceAligner.tokenSimilarity("swiftui", "swiftui"), 1.0, accuracy: 0.0001)
        XCTAssertEqual(SequenceAligner.tokenSimilarity("3", "三"), 0.95, accuracy: 0.0001)
        XCTAssertEqual(SequenceAligner.tokenSimilarity("speach", "speech"), 0.85, accuracy: 0.0001)
        XCTAssertEqual(SequenceAligner.tokenSimilarity("teleprompters", "telepromter"), 0.80, accuracy: 0.0001)
        XCTAssertEqual(SequenceAligner.boundedLevenshtein("latency", "latencies", maxDistance: 1), nil)

        let pattern = ["welcome", "to", "our", "demo"]
        let stream = ["um", "so", "welcome", "to", "our", "demo", "next"]
        let score = SequenceAligner.align(pattern: pattern, stream: stream)
        XCTAssertEqual(score.coverage, 1.0, accuracy: 0.0001)
        XCTAssertEqual(score.matchedCount, 4)
        XCTAssertTrue(score.tailAnchorMatched)
        XCTAssertEqual(score.streamStartIndex, 2)
        XCTAssertEqual(score.streamEndIndex, 6)
    }

    func testUtteranceSegmentTrackerDriftAndReset() {
        var tracker = UtteranceSegmentTracker()

        let id1 = tracker.segmentID(startSeconds: 2.0, durationSeconds: 1.2, isFinal: false)
        // Volatile -> final drift within [-0.50, +0.35] around active range reuses same segmentID
        let id2 = tracker.segmentID(startSeconds: 2.4, durationSeconds: 1.4, isFinal: true)
        XCTAssertEqual(id1, id2)

        // New utterance after finalization allocates a fresh segmentID
        let id3 = tracker.segmentID(startSeconds: 4.0, durationSeconds: 0.8, isFinal: false)
        XCTAssertNotEqual(id1, id3)

        // Non-finite inputs must never crash or produce NaN
        let safeID = tracker.segmentID(startSeconds: .nan, durationSeconds: -.infinity, isFinal: true)
        XCTAssertFalse(safeID.isEmpty)
    }

    func testContextualHintExtractorPrioritizesASCIIAndCaps() {
        let sentences = ScriptSegmenter.segment("使用 SwiftUI 與 SpeechAnalyzer 降低 Latency。SwiftUI 很流暢。")
        let extracted = ContextualHintExtractor.extract(from: sentences, maxCount: 4)
        XCTAssertEqual(extracted, ["SwiftUI", "SpeechAnalyzer", "Latency", "使用 SwiftUI 與 SpeechAnalyzer 降低 Latency。"])

        let sanitized = ContextualHintExtractor.sanitize(["  SwiftUI ", "", "   ", "SwiftUI", "WebRTC", "Zoom"], maxCount: 2)
        XCTAssertEqual(sanitized, ["SwiftUI", "WebRTC"])
        XCTAssertEqual(ContextualHintExtractor.sanitize(["SwiftUI"], maxCount: 0), [])
    }
}
