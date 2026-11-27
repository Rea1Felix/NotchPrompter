import XCTest
import CoreGraphics
import NotchPrompterCore

final class NotchPlacementCalculatorTests: XCTestCase {
    func testHasNotchDetection() {
        let notched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944),
            safeAreaTopInset: 38,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 944, width: 650, height: 38),
            auxiliaryTopRightArea: CGRect(x: 862, y: 944, width: 650, height: 38),
            isBuiltIn: true
        )
        XCTAssertTrue(NotchPlacementCalculator.hasNotch(in: notched))

        let external = ScreenGeometry(
            frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 1512, y: 0, width: 1920, height: 1055),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )
        XCTAssertFalse(NotchPlacementCalculator.hasNotch(in: external))

        let invalidGap = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875),
            safeAreaTopInset: 25,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 875, width: 720, height: 25),
            auxiliaryTopRightArea: CGRect(x: 720, y: 875, width: 720, height: 25),
            isBuiltIn: true
        )
        XCTAssertFalse(NotchPlacementCalculator.hasNotch(in: invalidGap))
    }

    func testDefaultPanelFrameWithNotch() {
        // Asymmetric aux areas to verify center is derived from gap between left.maxX and right.minX.
        let screen = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 40, width: 1512, height: 904),
            safeAreaTopInset: 38,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 944, width: 640, height: 38),
            auxiliaryTopRightArea: CGRect(x: 860, y: 944, width: 652, height: 38),
            isBuiltIn: true
        )
        let result = NotchPlacementCalculator.defaultPanelFrame(
            for: screen,
            panelSize: CGSize(width: 560, height: 140),
            topMargin: 6,
            horizontalPadding: 12
        )

        XCTAssertTrue(result.hasNotch)
        XCTAssertEqual(result.anchorCenterX, 750, accuracy: 0.01)
        XCTAssertEqual(result.anchorTopY, 938, accuracy: 0.01)
        XCTAssertEqual(result.panelFrame.midX, 750, accuracy: 0.01)
        XCTAssertEqual(result.panelFrame.maxY, 938, accuracy: 0.01)
        XCTAssertEqual(result.panelFrame.size, CGSize(width: 560, height: 140))
    }

    func testDefaultPanelFrameWithoutNotch() {
        let external = ScreenGeometry(
            frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 1512, y: 0, width: 1920, height: 1055),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )
        let result = NotchPlacementCalculator.defaultPanelFrame(
            for: external,
            panelSize: CGSize(width: 560, height: 140),
            topMargin: 6,
            horizontalPadding: 12
        )

        XCTAssertFalse(result.hasNotch)
        XCTAssertEqual(result.anchorCenterX, 2472, accuracy: 0.01)
        XCTAssertEqual(result.anchorTopY, 1049, accuracy: 0.01)
        XCTAssertEqual(result.panelFrame.midX, 2472, accuracy: 0.01)
        XCTAssertEqual(result.panelFrame.maxY, 1049, accuracy: 0.01)
    }

    func testSmallScreenSafetyDoesNotCrash() {
        let tinyScreen = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 400, height: 300),
            visibleFrame: CGRect(x: 0, y: 0, width: 400, height: 275),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: true
        )
        let result = NotchPlacementCalculator.defaultPanelFrame(
            for: tinyScreen,
            panelSize: CGSize(width: 560, height: 320),
            topMargin: 6,
            horizontalPadding: 12
        )

        XCTAssertEqual(result.panelFrame.midX, 200, accuracy: 0.01)
        XCTAssertEqual(result.panelFrame.size, CGSize(width: 560, height: 320))
    }

    func testResizedFrameKeepingTopAnchorAndCenter() {
        let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)
        let initial = CGRect(x: 476, y: 798, width: 560, height: 140) // maxY = 938 (6pt below menu bar)

        let taller = NotchPlacementCalculator.resizedFrameKeepingTopAnchor(
            currentFrame: initial,
            newSize: CGSize(width: 560, height: 200),
            within: visible,
            padding: 12
        )
        XCTAssertEqual(taller.maxY, 938, accuracy: 0.01)
        XCTAssertEqual(taller.midX, 756, accuracy: 0.01)
        XCTAssertEqual(taller.minY, 738, accuracy: 0.01)

        let shorter = NotchPlacementCalculator.resizedFrameKeepingTopAnchor(
            currentFrame: taller,
            newSize: CGSize(width: 600, height: 110),
            within: visible,
            padding: 12
        )
        XCTAssertEqual(shorter.maxY, 938, accuracy: 0.01)
        XCTAssertEqual(shorter.midX, 756, accuracy: 0.01)
        XCTAssertEqual(shorter.width, 600, accuracy: 0.01)
    }

    func testClampedFrameWithinVisibleBounds() {
        let visible = CGRect(x: 100, y: 50, width: 1000, height: 700)
        let offLeftTop = CGRect(x: -50, y: 900, width: 300, height: 120)
        let clamped = NotchPlacementCalculator.clampedFrame(offLeftTop, within: visible, padding: 8)

        XCTAssertEqual(clamped.minX, 108, accuracy: 0.01)
        XCTAssertEqual(clamped.maxY, 742, accuracy: 0.01)
        XCTAssertEqual(clamped.size, CGSize(width: 300, height: 120))
    }

    func testPreferredScreenIndexSelection() {
        XCTAssertNil(NotchPlacementCalculator.preferredScreenIndex(from: []))

        let external = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1055),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )
        let builtInNoNotch = ScreenGeometry(
            frame: CGRect(x: 1920, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 1920, y: 0, width: 1440, height: 875),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: true
        )
        let builtInNotch = ScreenGeometry(
            frame: CGRect(x: 3360, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 3360, y: 0, width: 1512, height: 944),
            safeAreaTopInset: 38,
            auxiliaryTopLeftArea: CGRect(x: 3360, y: 944, width: 650, height: 38),
            auxiliaryTopRightArea: CGRect(x: 4222, y: 944, width: 650, height: 38),
            isBuiltIn: true
        )

        XCTAssertEqual(
            NotchPlacementCalculator.preferredScreenIndex(from: [external, builtInNoNotch, builtInNotch]),
            2
        )
        XCTAssertEqual(
            NotchPlacementCalculator.preferredScreenIndex(from: [external, builtInNoNotch]),
            1
        )
        XCTAssertEqual(
            NotchPlacementCalculator.preferredScreenIndex(from: [external]),
            0
        )
    }

    func testGlowIntensityPresetProperties() {
        XCTAssertEqual(GlowIntensityPreset.allCases, [.off, .subtle, .standard, .vivid])
        XCTAssertEqual(GlowIntensityPreset.off.displayName, "關閉")
        XCTAssertEqual(GlowIntensityPreset.off.multiplier, 0.0, accuracy: 0.001)
        XCTAssertEqual(GlowIntensityPreset.subtle.displayName, "柔和")
        XCTAssertEqual(GlowIntensityPreset.subtle.multiplier, 0.55, accuracy: 0.001)
        XCTAssertEqual(GlowIntensityPreset.standard.displayName, "標準")
        XCTAssertEqual(GlowIntensityPreset.standard.multiplier, 1.0, accuracy: 0.001)
        XCTAssertEqual(GlowIntensityPreset.vivid.displayName, "鮮明")
        XCTAssertEqual(GlowIntensityPreset.vivid.multiplier, 1.45, accuracy: 0.001)
    }

    func testScriptMetricsComputeAndFormattedDuration() {
        let empty = ScriptMetrics.compute(from: [], language: .traditionalChineseTW)
        XCTAssertEqual(empty, ScriptMetrics(sentenceCount: 0, characterCount: 0, wordCount: 0, estimatedSeconds: 0))
        XCTAssertEqual(empty.formattedDuration, "0 秒")

        let zhScript = ScriptSegmenter.segment("大家好，今天介紹這套語音提詞器。")
        let zhMetrics = ScriptMetrics.compute(from: zhScript, language: .traditionalChineseTW)
        XCTAssertEqual(zhMetrics.sentenceCount, 1)
        XCTAssertEqual(zhMetrics.characterCount, 14)
        XCTAssertEqual(zhMetrics.wordCount, 0)
        XCTAssertEqual(zhMetrics.estimatedSeconds, 4) // ceil(14 / 3.67) = 4
        XCTAssertEqual(zhMetrics.formattedDuration, "約 4 秒")

        let enScript = ScriptSegmenter.segment("Welcome everyone to our live demo today.")
        let enMetrics = ScriptMetrics.compute(from: enScript, language: .englishUS)
        XCTAssertEqual(enMetrics.sentenceCount, 1)
        XCTAssertEqual(enMetrics.characterCount, 0)
        XCTAssertEqual(enMetrics.wordCount, 7)
        XCTAssertEqual(enMetrics.estimatedSeconds, 4) // ceil(7 / 2.33) = 4

        let mixedScript = ScriptSegmenter.segment("使用 SwiftUI 與 SpeechAnalyzer 降低 Latency。")
        let mixedMetrics = ScriptMetrics.compute(from: mixedScript, language: .traditionalChineseTW)
        XCTAssertEqual(mixedMetrics.sentenceCount, 1)
        XCTAssertEqual(mixedMetrics.characterCount, 5)
        XCTAssertEqual(mixedMetrics.wordCount, 3)
        XCTAssertEqual(mixedMetrics.estimatedSeconds, 3) // ceil(5/3.67 + 3/2.33) = 3

        let oneMinute = ScriptMetrics(sentenceCount: 1, characterCount: 220, wordCount: 0, estimatedSeconds: 60)
        XCTAssertEqual(oneMinute.formattedDuration, "約 1 分鐘")
        let minuteAndSeconds = ScriptMetrics(sentenceCount: 1, characterCount: 275, wordCount: 0, estimatedSeconds: 75)
        XCTAssertEqual(minuteAndSeconds.formattedDuration, "約 1 分 15 秒")
    }

    func testNotchMetricsExtraction() {
        let notched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 663.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 848.5, y: 950, width: 663.5, height: 32),
            isBuiltIn: true
        )
        let notchedMetrics = NotchPlacementCalculator.notchMetrics(in: notched)
        XCTAssertTrue(notchedMetrics.hasNotch)
        XCTAssertEqual(notchedMetrics.notchWidth, 185, accuracy: 0.01)
        XCTAssertEqual(notchedMetrics.notchHeight, 32, accuracy: 0.01)
        XCTAssertEqual(notchedMetrics.notchCenterX, 756, accuracy: 0.01)

        let nonNotch = ScreenGeometry(
            frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 1512, y: 0, width: 1920, height: 1055),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )
        let plainMetrics = NotchPlacementCalculator.notchMetrics(in: nonNotch)
        XCTAssertFalse(plainMetrics.hasNotch)
        XCTAssertEqual(plainMetrics.notchWidth, 0)
        XCTAssertEqual(plainMetrics.notchHeight, 0)
        XCTAssertEqual(plainMetrics.notchCenterX, 2472, accuracy: 0.01)
    }

    func testFusedDockedPlacementWithAndWithoutNotch() {
        let notched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 663.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 848.5, y: 950, width: 663.5, height: 32),
            isBuiltIn: true
        )
        let docked = NotchPlacementCalculator.fusedDockedPlacement(
            for: notched,
            visualSize: CGSize(width: 560, height: 140),
            glowBleed: 32
        )

        XCTAssertEqual(docked.dockMode, .dockedToNotch)
        XCTAssertTrue(docked.notchMetrics.hasNotch)
        XCTAssertEqual(docked.visualFrame.maxY, 982, accuracy: 0.01)
        XCTAssertEqual(docked.visualFrame.midX, 756, accuracy: 0.01)
        XCTAssertEqual(docked.visualFrame.size, CGSize(width: 560, height: 140))
        XCTAssertEqual(docked.bleedInsets, GlowBleedInsets(top: 0, left: 32, bottom: 32, right: 32))
        XCTAssertEqual(docked.windowFrame, CGRect(x: 444, y: 810, width: 624, height: 172))

        // Non-notch screen falls back cleanly to detachedFloating with topBleed clamped below screen top
        let nonNotch = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1055),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )
        let fallback = NotchPlacementCalculator.fusedDockedPlacement(
            for: nonNotch,
            visualSize: CGSize(width: 560, height: 140),
            glowBleed: 32,
            topMarginWhenNoNotch: 8
        )

        XCTAssertEqual(fallback.dockMode, .detachedFloating)
        XCTAssertFalse(fallback.notchMetrics.hasNotch)
        XCTAssertEqual(fallback.visualFrame.maxY, 1047, accuracy: 0.01)
        XCTAssertEqual(fallback.visualFrame.midX, 960, accuracy: 0.01)
        // screen.frame.maxY (1080) - visualFrame.maxY (1047) = 33 >= 32
        XCTAssertEqual(fallback.bleedInsets, GlowBleedInsets(top: 32, left: 32, bottom: 32, right: 32))
        XCTAssertEqual(fallback.windowFrame.maxY, 1079, accuracy: 0.01)
    }

    func testDetachedFloatingPlacementClampingAndTopBleed() {
        let notched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 663.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 848.5, y: 950, width: 663.5, height: 32),
            isBuiltIn: true
        )

        let detached = NotchPlacementCalculator.detachedFloatingPlacement(
            visualCenterX: 100,
            visualTopY: 960,
            visualSize: CGSize(width: 560, height: 140),
            in: notched,
            glowBleed: 32,
            padding: 8
        )

        XCTAssertEqual(detached.dockMode, .detachedFloating)
        XCTAssertEqual(detached.visualFrame.minX, 8, accuracy: 0.01)
        XCTAssertEqual(detached.visualFrame.maxY, 942, accuracy: 0.01)
        XCTAssertEqual(detached.bleedInsets, GlowBleedInsets(top: 32, left: 32, bottom: 32, right: 32))
        XCTAssertEqual(detached.windowFrame.maxY, 974, accuracy: 0.01)

        // When menu bar is absent so top margin < glowBleed, topBleed shrinks to stay inside screen.frame
        let borderlessScreen = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: true
        )
        let tightTop = NotchPlacementCalculator.detachedFloatingPlacement(
            visualCenterX: 720,
            visualTopY: 900,
            visualSize: CGSize(width: 560, height: 140),
            in: borderlessScreen,
            glowBleed: 32,
            padding: 8
        )
        XCTAssertEqual(tightTop.visualFrame.maxY, 892, accuracy: 0.01)
        XCTAssertEqual(tightTop.bleedInsets.top, 8, accuracy: 0.01)
        XCTAssertEqual(tightTop.windowFrame.maxY, 900, accuracy: 0.01)
    }

    func testShouldSnapToNotchZones() {
        let notched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 663.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 848.5, y: 950, width: 663.5, height: 32),
            isBuiltIn: true
        )

        // Inside snap zone: maxY >= 982 - 32 - 28 (922), midX within 70pt of 756
        let nearNotch = CGRect(x: 780 - 280, y: 930 - 140, width: 560, height: 140)
        XCTAssertTrue(NotchPlacementCalculator.shouldSnapToNotch(visualFrame: nearNotch, in: notched))

        // Vertically too far below notch
        let tooLow = CGRect(x: 756 - 280, y: 800 - 140, width: 560, height: 140)
        XCTAssertFalse(NotchPlacementCalculator.shouldSnapToNotch(visualFrame: tooLow, in: notched))

        // Horizontally too far from notch center
        let tooFarRight = CGRect(x: 900 - 280, y: 940 - 140, width: 560, height: 140)
        XCTAssertFalse(NotchPlacementCalculator.shouldSnapToNotch(visualFrame: tooFarRight, in: notched))

        // Non-notch screen never snaps
        let plain = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1055),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )
        XCTAssertFalse(NotchPlacementCalculator.shouldSnapToNotch(visualFrame: CGRect(x: 680, y: 900, width: 560, height: 140), in: plain))
    }

    func testDefaultGlowBleedIs56Points() {
        let notched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 663.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 848.5, y: 950, width: 663.5, height: 32),
            isBuiltIn: true
        )

        let docked = NotchPlacementCalculator.fusedDockedPlacement(
            for: notched,
            visualSize: CGSize(width: 560, height: 140)
        )
        XCTAssertEqual(docked.bleedInsets, GlowBleedInsets(top: 0, left: 56, bottom: 56, right: 56))
        XCTAssertEqual(docked.windowFrame, CGRect(x: 420, y: 786, width: 672, height: 196))

        let detached = NotchPlacementCalculator.detachedFloatingPlacement(
            visualCenterX: 756,
            visualTopY: 850,
            visualSize: CGSize(width: 560, height: 140),
            in: notched
        )
        XCTAssertEqual(detached.bleedInsets, GlowBleedInsets(top: 56, left: 56, bottom: 56, right: 56))
        XCTAssertEqual(detached.windowFrame, CGRect(x: 420, y: 654, width: 672, height: 252))
    }

    func testWideThreeColumnOverlayPlacementAndGlowBleed40AndZero() {
        let notched14 = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 663.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 848.5, y: 950, width: 663.5, height: 32),
            isBuiltIn: true
        )

        let wide = NotchPlacementCalculator.fusedDockedPlacement(
            for: notched14,
            visualSize: CGSize(width: 1100, height: 260),
            glowBleed: OverlaySizeLimits.defaultGlowBleed
        )
        XCTAssertEqual(wide.dockMode, .dockedToNotch)
        XCTAssertEqual(wide.visualFrame.midX, 756, accuracy: 0.01)
        XCTAssertEqual(wide.visualFrame.maxY, 982, accuracy: 0.01)
        XCTAssertEqual(wide.visualFrame.size, CGSize(width: 1100, height: 260))
        XCTAssertEqual(wide.bleedInsets, GlowBleedInsets(top: 0, left: 40, bottom: 40, right: 40))
        XCTAssertEqual(wide.windowFrame, CGRect(x: 166, y: 682, width: 1180, height: 300))

        let zeroBleed = NotchPlacementCalculator.fusedDockedPlacement(
            for: notched14,
            visualSize: CGSize(width: OverlaySizeLimits.maxWidth, height: OverlaySizeLimits.maxHeight),
            glowBleed: 0
        )
        XCTAssertEqual(zeroBleed.bleedInsets, .zero)
        XCTAssertEqual(zeroBleed.windowFrame, zeroBleed.visualFrame)
        XCTAssertEqual(zeroBleed.visualFrame.midX, 756, accuracy: 0.01)
        XCTAssertEqual(zeroBleed.visualFrame.maxY, 982, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(zeroBleed.visualFrame.minX, 12)
        XCTAssertLessThanOrEqual(zeroBleed.visualFrame.maxX, 1500)

        let detached40 = NotchPlacementCalculator.detachedFloatingPlacement(
            visualCenterX: 756,
            visualTopY: 850,
            visualSize: CGSize(width: 1100, height: 260),
            in: notched14,
            glowBleed: 40
        )
        XCTAssertEqual(detached40.bleedInsets, GlowBleedInsets(top: 40, left: 40, bottom: 40, right: 40))
        XCTAssertEqual(detached40.windowFrame, CGRect(x: 166, y: 550, width: 1180, height: 340))
    }

    func testOversizedWidthOnNarrowDisplayClampsWithoutNegativeCoordinates() {
        let narrowNotch = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 800, height: 600),
            visibleFrame: CGRect(x: 0, y: 0, width: 800, height: 568),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 568, width: 320, height: 32),
            auxiliaryTopRightArea: CGRect(x: 480, y: 568, width: 320, height: 32),
            isBuiltIn: true
        )
        let dockedNarrow = NotchPlacementCalculator.fusedDockedPlacement(
            for: narrowNotch,
            visualSize: CGSize(width: OverlaySizeLimits.maxWidth, height: 260),
            glowBleed: OverlaySizeLimits.defaultGlowBleed
        )
        XCTAssertEqual(dockedNarrow.visualFrame.width, 776, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(dockedNarrow.visualFrame.minX, 0)
        XCTAssertLessThanOrEqual(dockedNarrow.visualFrame.maxX, 800)
        XCTAssertEqual(dockedNarrow.visualFrame.maxY, 600, accuracy: 0.01)

        let narrowPlain = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 800, height: 600),
            visibleFrame: CGRect(x: 0, y: 0, width: 800, height: 575),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )
        let detachedNarrow = NotchPlacementCalculator.detachedFloatingPlacement(
            visualCenterX: 400,
            visualTopY: 540,
            visualSize: CGSize(width: OverlaySizeLimits.maxWidth, height: 260),
            in: narrowPlain,
            glowBleed: 40,
            padding: 8
        )
        XCTAssertEqual(detachedNarrow.visualFrame.width, 784, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(detachedNarrow.visualFrame.minX, 0)
        XCTAssertLessThanOrEqual(detachedNarrow.visualFrame.maxX, 800)
        XCTAssertGreaterThanOrEqual(detachedNarrow.visualFrame.minY, 0)
    }

    func testOverlayContextOptionsAndSizeLimits() {
        let defaultOptions = OverlayContextOptions()
        XCTAssertTrue(defaultOptions.showPreviousContext)
        XCTAssertTrue(defaultOptions.showNextContext)

        let leftOnly = OverlayContextOptions(showPreviousContext: true, showNextContext: false)
        let rightOnly = OverlayContextOptions(showPreviousContext: false, showNextContext: true)
        let bothOff = OverlayContextOptions(showPreviousContext: false, showNextContext: false)

        XCTAssertNotEqual(defaultOptions, leftOnly)
        XCTAssertNotEqual(leftOnly, rightOnly)
        XCTAssertNotEqual(rightOnly, bothOff)
        XCTAssertFalse(bothOff.showPreviousContext)
        XCTAssertFalse(bothOff.showNextContext)

        XCTAssertEqual(OverlaySizeLimits.minWidth, 460)
        XCTAssertEqual(OverlaySizeLimits.maxWidth, 1180)
        XCTAssertEqual(OverlaySizeLimits.defaultWidth, 740)
        XCTAssertEqual(OverlaySizeLimits.minHeight, 120)
        XCTAssertEqual(OverlaySizeLimits.maxHeight, 320)
        XCTAssertEqual(OverlaySizeLimits.defaultHeight, 172)
        XCTAssertEqual(OverlaySizeLimits.minPrimaryColumnWidth, 180)
        XCTAssertEqual(OverlaySizeLimits.maxPrimaryColumnWidth, 720)
        XCTAssertEqual(OverlaySizeLimits.defaultPrimaryColumnWidth, 360)
        XCTAssertEqual(OverlaySizeLimits.defaultGlowBleed, 40)
    }

    func testOverlayColumnLayoutKeepsPrimaryColumnCenteredAcrossAllContextModes() {
        let stageWidth: CGFloat = 692 // 740 - 48 horizontal padding
        let divider: CGFloat = 20.5

        // 1. Both wings ON with tight 240px primary column to minimize eye drift
        let bothTight = OverlayColumnLayout.compute(
            stageWidth: stageWidth,
            preferredCenterWidth: 240,
            showPreviousContext: true,
            showNextContext: true,
            dividerSlotWidth: divider
        )
        XCTAssertEqual(bothTight.centerWidth, 240, accuracy: 0.01)
        XCTAssertEqual(bothTight.leftWingWidth, bothTight.rightWingWidth, accuracy: 0.01)
        XCTAssertEqual(
            bothTight.leftWingWidth + divider + bothTight.centerWidth + divider + bothTight.rightWingWidth,
            stageWidth,
            accuracy: 0.01
        )
        let bothCenterMidX = bothTight.leftWingWidth + divider + bothTight.centerWidth * 0.5
        XCTAssertEqual(bothCenterMidX, stageWidth * 0.5, accuracy: 0.01)

        // 2. Left wing ONLY: primary column stays centered right beneath the camera notch
        let leftOnly = OverlayColumnLayout.compute(
            stageWidth: stageWidth,
            preferredCenterWidth: 280,
            showPreviousContext: true,
            showNextContext: false,
            dividerSlotWidth: divider
        )
        XCTAssertEqual(leftOnly.centerWidth, 280, accuracy: 0.01)
        XCTAssertEqual(
            leftOnly.leftWingWidth + divider + leftOnly.centerWidth + leftOnly.trailingEmptyWidth,
            stageWidth,
            accuracy: 0.01
        )
        let leftOnlyCenterMidX = leftOnly.leftWingWidth + divider + leftOnly.centerWidth * 0.5
        XCTAssertEqual(leftOnlyCenterMidX, stageWidth * 0.5, accuracy: 0.01)

        // 3. Right wing ONLY: primary column stays centered right beneath the camera notch
        let rightOnly = OverlayColumnLayout.compute(
            stageWidth: stageWidth,
            preferredCenterWidth: 280,
            showPreviousContext: false,
            showNextContext: true,
            dividerSlotWidth: divider
        )
        XCTAssertEqual(rightOnly.centerWidth, 280, accuracy: 0.01)
        XCTAssertEqual(
            rightOnly.leadingEmptyWidth + rightOnly.centerWidth + divider + rightOnly.rightWingWidth,
            stageWidth,
            accuracy: 0.01
        )
        let rightOnlyCenterMidX = rightOnly.leadingEmptyWidth + rightOnly.centerWidth * 0.5
        XCTAssertEqual(rightOnlyCenterMidX, stageWidth * 0.5, accuracy: 0.01)

        // 4. Both wings OFF (single-column mode): narrows reading text symmetrically under notch
        let centerOnly = OverlayColumnLayout.compute(
            stageWidth: stageWidth,
            preferredCenterWidth: 260,
            showPreviousContext: false,
            showNextContext: false,
            dividerSlotWidth: divider
        )
        XCTAssertEqual(centerOnly.centerWidth, 260, accuracy: 0.01)
        XCTAssertEqual(centerOnly.leadingEmptyWidth, centerOnly.trailingEmptyWidth, accuracy: 0.01)
        XCTAssertEqual(
            centerOnly.leadingEmptyWidth + centerOnly.centerWidth + centerOnly.trailingEmptyWidth,
            stageWidth,
            accuracy: 0.01
        )

        // 5. Clamping when preferredCenterWidth exceeds available room on compact window
        let compactClamped = OverlayColumnLayout.compute(
            stageWidth: 412, // 460 - 48
            preferredCenterWidth: 720,
            showPreviousContext: true,
            showNextContext: true,
            dividerSlotWidth: divider
        )
        XCTAssertGreaterThanOrEqual(compactClamped.leftWingWidth, 80)
        XCTAssertEqual(
            compactClamped.leftWingWidth + divider + compactClamped.centerWidth + divider + compactClamped.rightWingWidth,
            412,
            accuracy: 0.01
        )
    }
}
