import CoreGraphics
import NotchPrompterCore
import XCTest

final class ArchitectureContractTests: XCTestCase {
    func testOverlayColumnLayoutExhaustiveMatrix() {
        let widths: [CGFloat] = [460, 560, 680, 820, 960, 1180]
        let primaryWidths: [CGFloat] = [180, 260, 360, 480, 620, 720]
        let contextModes: [(Bool, Bool)] = [
            (true, true),
            (true, false),
            (false, true),
            (false, false)
        ]
        let horizontalInset: CGFloat = 48.0
        let dividerSlot: CGFloat = 20.5

        for panelWidth in widths {
            let stageWidth = panelWidth - horizontalInset
            for primaryWidth in primaryWidths {
                for (showPrev, showNext) in contextModes {
                    let layout = OverlayColumnLayout.compute(
                        stageWidth: stageWidth,
                        preferredCenterWidth: primaryWidth,
                        showPreviousContext: showPrev,
                        showNextContext: showNext,
                        dividerSlotWidth: dividerSlot
                    )

                    XCTAssertTrue(layout.leadingEmptyWidth.isFinite && layout.leadingEmptyWidth >= 0)
                    XCTAssertTrue(layout.leftWingWidth.isFinite && layout.leftWingWidth >= 0)
                    XCTAssertTrue(layout.centerWidth.isFinite && layout.centerWidth > 0)
                    XCTAssertTrue(layout.rightWingWidth.isFinite && layout.rightWingWidth >= 0)
                    XCTAssertTrue(layout.trailingEmptyWidth.isFinite && layout.trailingEmptyWidth >= 0)

                    if !showPrev {
                        XCTAssertEqual(layout.leftWingWidth, 0, accuracy: 0.001)
                    }
                    if !showNext {
                        XCTAssertEqual(layout.rightWingWidth, 0, accuracy: 0.001)
                    }

                    let dividerCount = CGFloat((showPrev ? 1 : 0) + (showNext ? 1 : 0))
                    let totalWidth = layout.leadingEmptyWidth
                        + layout.leftWingWidth
                        + layout.centerWidth
                        + layout.rightWingWidth
                        + layout.trailingEmptyWidth
                        + dividerCount * dividerSlot
                    XCTAssertEqual(totalWidth, stageWidth, accuracy: 0.01)

                    let centerMidX = layout.leadingEmptyWidth
                        + layout.leftWingWidth
                        + (showPrev ? dividerSlot : 0)
                        + layout.centerWidth * 0.5
                    let stageMidX = stageWidth * 0.5

                    if showPrev == showNext {
                        XCTAssertEqual(centerMidX, stageMidX, accuracy: 0.01)
                    } else {
                        // Single-wing keeps camera-axis centering whenever symmetric room allows.
                        let usable = stageWidth - dividerSlot
                        let minWing = min(OverlaySizeLimits.minContextWingWidth, usable * 0.25)
                        let halfMargin = (stageWidth - layout.centerWidth) * 0.5
                        if halfMargin - dividerSlot >= minWing - 0.01 {
                            XCTAssertEqual(centerMidX, stageMidX, accuracy: 0.01)
                        }
                    }
                }
            }
        }
    }

    func testGlowBleedInsetsContractInvariants() {
        XCTAssertEqual(OverlaySizeLimits.defaultGlowBleed, 40)

        let rects: [CGRect] = [
            CGRect(x: 400, y: 700, width: 740, height: 172),
            CGRect(x: -1400, y: 120, width: 600, height: 220),
            CGRect(x: 0, y: 0, width: 460, height: 120)
        ]
        let insetsList: [GlowBleedInsets] = [
            .zero,
            GlowBleedInsets(top: 0, left: 40, bottom: 40, right: 40),
            GlowBleedInsets(top: 40, left: 40, bottom: 40, right: 40),
            GlowBleedInsets(top: 12, left: 24, bottom: 36, right: 24)
        ]

        for rect in rects {
            for bleed in insetsList {
                let expanded = bleed.expand(rect)
                XCTAssertEqual(bleed.inset(expanded), rect)
            }
        }

        let tiny = CGRect(x: 10, y: 20, width: 15, height: 8)
        let clampedInset = GlowBleedInsets(top: 40, left: 40, bottom: 40, right: 40).inset(tiny)
        XCTAssertEqual(clampedInset.origin, CGPoint(x: 50, y: 60))
        XCTAssertEqual(clampedInset.size, .zero)
    }

    func testNotchPlacementAndAppearanceBoundsContractInvariants() {
        let notched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 663.5, height: 32),
            auxiliaryTopRightArea: CGRect(x: 848.5, y: 950, width: 663.5, height: 32),
            isBuiltIn: true
        )
        let nonNotched = ScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1055),
            safeAreaTopInset: 0,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            isBuiltIn: false
        )

        let appearanceSizes: [CGSize] = [
            CGSize(width: OverlaySizeLimits.minWidth, height: OverlaySizeLimits.minHeight),
            CGSize(width: OverlaySizeLimits.defaultWidth, height: OverlaySizeLimits.defaultHeight),
            CGSize(width: OverlaySizeLimits.maxWidth, height: OverlaySizeLimits.maxHeight),
            CGSize(width: OverlaySizeLimits.defaultWidth, height: OverlaySizeLimits.maxAutoExpandedHeight)
        ]

        for size in appearanceSizes {
            let docked = NotchPlacementCalculator.fusedDockedPlacement(for: notched, visualSize: size)
            XCTAssertEqual(docked.dockMode, .dockedToNotch)
            XCTAssertEqual(docked.bleedInsets.top, 0)
            XCTAssertEqual(docked.bleedInsets.left, OverlaySizeLimits.defaultGlowBleed)
            XCTAssertEqual(docked.bleedInsets.bottom, OverlaySizeLimits.defaultGlowBleed)
            XCTAssertEqual(docked.bleedInsets.right, OverlaySizeLimits.defaultGlowBleed)
            XCTAssertEqual(docked.windowFrame, docked.bleedInsets.expand(docked.visualFrame))
            XCTAssertEqual(docked.visualFrame.maxY, notched.frame.maxY, accuracy: 0.01)

            let nonNotchedFallback = NotchPlacementCalculator.fusedDockedPlacement(for: nonNotched, visualSize: size)
            XCTAssertEqual(nonNotchedFallback.dockMode, .detachedFloating)
            XCTAssertGreaterThan(nonNotchedFallback.bleedInsets.top, 0)

            let floating = NotchPlacementCalculator.detachedFloatingPlacement(
                visualCenterX: 756,
                visualTopY: 700,
                visualSize: size,
                in: notched
            )
            XCTAssertEqual(floating.dockMode, .detachedFloating)
            XCTAssertEqual(
                floating.bleedInsets,
                GlowBleedInsets(
                    top: OverlaySizeLimits.defaultGlowBleed,
                    left: OverlaySizeLimits.defaultGlowBleed,
                    bottom: OverlaySizeLimits.defaultGlowBleed,
                    right: OverlaySizeLimits.defaultGlowBleed
                )
            )
            XCTAssertEqual(floating.windowFrame, floating.bleedInsets.expand(floating.visualFrame))
        }

        XCTAssertEqual(OverlaySizeLimits.minFontSize, 10)
        XCTAssertEqual(OverlaySizeLimits.maxFontSize, 36)
        XCTAssertEqual(OverlaySizeLimits.maxAutoExpandedHeight, 520)
        XCTAssertGreaterThanOrEqual(OverlaySizeLimits.maxAutoExpandedHeight, OverlaySizeLimits.maxHeight)
        XCTAssertEqual(OverlayOverflowMode.allCases, [.autoExpandHeight, .autoFitText])
        XCTAssertEqual(OverlayOverflowMode.autoExpandHeight.displayTitle, "自動增高")
        XCTAssertEqual(OverlayOverflowMode.autoFitText.displayTitle, "固定縮字")
        XCTAssertEqual(OverlaySizeLimits.minBackgroundOpacity, 0.20, accuracy: 0.0001)
        XCTAssertEqual(OverlaySizeLimits.maxBackgroundOpacity, 1.0, accuracy: 0.0001)
        XCTAssertEqual(OverlaySizeLimits.defaultBackgroundOpacity, 1.0, accuracy: 0.0001)

        let defaultAppearance = OverlayAppearanceConfig()
        XCTAssertEqual(defaultAppearance.overflowMode, .autoExpandHeight)
        XCTAssertEqual(defaultAppearance.backgroundOpacity, 1.0, accuracy: 0.0001)
        XCTAssertTrue((OverlaySizeLimits.minBackgroundOpacity...OverlaySizeLimits.maxBackgroundOpacity).contains(defaultAppearance.backgroundOpacity))
        XCTAssertTrue((OverlaySizeLimits.minFontSize...OverlaySizeLimits.maxFontSize).contains(defaultAppearance.fontSize))
        XCTAssertTrue((OverlaySizeLimits.minWidth...OverlaySizeLimits.maxWidth).contains(defaultAppearance.panelWidth))
        XCTAssertTrue((OverlaySizeLimits.minHeight...OverlaySizeLimits.maxHeight).contains(defaultAppearance.panelHeight))
        XCTAssertTrue((OverlaySizeLimits.minPrimaryColumnWidth...OverlaySizeLimits.maxPrimaryColumnWidth).contains(defaultAppearance.primaryColumnWidth))
    }

    func testTeleprompterMatcherCursorNavigationContracts() {
        let sentences = ScriptSegmenter.segment("第一句。第二句。第三句。第四句。")
        let matcher = TeleprompterMatcher(sentences: sentences)

        // Out-of-bounds jumps clamp safely within 0 ..< count
        XCTAssertEqual(matcher.jumpTo(-10), 0)
        XCTAssertEqual(matcher.jumpTo(999), 3)
        XCTAssertEqual(matcher.currentIndex, 3)

        // stepNext at last sentence is idempotent and does not complete
        XCTAssertEqual(matcher.stepNext(), 3)
        XCTAssertFalse(matcher.isCompleted)

        // stepPrevious walks backward and clamps at 0
        XCTAssertEqual(matcher.stepPrevious(), 2)
        XCTAssertEqual(matcher.stepPrevious(), 1)
        XCTAssertEqual(matcher.stepPrevious(), 0)
        XCTAssertEqual(matcher.stepPrevious(), 0)

        // Stale epoch after manual navigation must be rejected cleanly
        let staleEpoch = matcher.sessionEpoch
        XCTAssertEqual(matcher.stepNext(), 1)
        let staleDecision = matcher.process(
            RecognitionUpdate(segmentID: "seg-stale", text: "第二句", isFinal: true),
            epoch: staleEpoch
        )
        XCTAssertEqual(staleDecision.action, .stay(reason: .pausedOrLocked))
        XCTAssertEqual(matcher.currentIndex, 1)

        // Completing the script then stepping previous clears completion cleanly
        XCTAssertEqual(matcher.jumpTo(3), 3)
        let completed = matcher.process(RecognitionUpdate(segmentID: "seg-end", text: "第四句", isFinal: true))
        XCTAssertEqual(completed.action, .completeScript)
        XCTAssertTrue(matcher.isCompleted)
        XCTAssertEqual(matcher.stepPrevious(), 2)
        XCTAssertFalse(matcher.isCompleted)

        // resetToStart returns to 0 and increments epoch
        let epochBeforeReset = matcher.sessionEpoch
        matcher.resetToStart()
        XCTAssertEqual(matcher.currentIndex, 0)
        XCTAssertFalse(matcher.isCompleted)
        XCTAssertGreaterThan(matcher.sessionEpoch, epochBeforeReset)

        // Empty script navigation is safe and idempotent
        let emptyMatcher = TeleprompterMatcher(sentences: [])
        XCTAssertEqual(emptyMatcher.stepNext(), 0)
        XCTAssertEqual(emptyMatcher.stepPrevious(), 0)
        XCTAssertEqual(emptyMatcher.jumpTo(4), 0)
    }
}
