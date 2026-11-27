import XCTest
import NotchPrompterCore

final class TeleprompterMatcherTests: XCTestCase {
    func testTraditionalChineseSequentialAdvanceAndVariants() {
        let script = """
        臺灣的研發團隊為大家準備了新系統。
        請看第3點裡面的展示內容。
        我們這裏有兩個重點要分享。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        // Simplified / variant equivalents + Chinese digit vs Arabic digit
        let d1 = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "台湾的研发团队为大家准备了新系统",
            isFinal: true
        ))
        XCTAssertEqual(d1, MatchDecision(
            previousIndex: 0,
            currentIndex: 1,
            isCompleted: false,
            action: .advanceTo(index: 1, kind: .completedCurrent)
        ))

        let d2 = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "请看第三点里面的展示内容",
            isFinal: true
        ))
        XCTAssertEqual(d2, MatchDecision(
            previousIndex: 1,
            currentIndex: 2,
            isCompleted: false,
            action: .advanceTo(index: 2, kind: .completedCurrent)
        ))

        let d3 = matcher.process(RecognitionUpdate(
            segmentID: "seg-3",
            text: "我们这里有2个重点要分享",
            isFinal: true
        ))
        XCTAssertEqual(d3, MatchDecision(
            previousIndex: 2,
            currentIndex: 2,
            isCompleted: true,
            action: .completeScript
        ))
    }

    func testEnglishNormalAdvanceAndFuzzyASRTolerance() {
        let script = """
        Welcome everyone to our live product presentation today.
        Our teleprompter improves speech latency significantly.
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        let d1 = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "welcome everyone to our live product presentation today",
            isFinal: false
        ))
        XCTAssertEqual(d1.action, .advanceTo(index: 1, kind: .completedCurrent))

        // Small ASR typos on >=5 and >=8 ASCII tokens ("telepromter", "speach", "latncy")
        let d2 = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "our telepromter improves speach latency significantly",
            isFinal: true
        ))
        XCTAssertEqual(d2.action, .completeScript)
        XCTAssertTrue(matcher.isCompleted)
    }

    func testVolatileToVolatileToFinalSameSegmentNeverDoubleAdvances() {
        let script = """
        今天我們來介紹語音提詞系統。
        接下來展示自動跟讀功能。
        最後是問答時間。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        let v1 = matcher.process(RecognitionUpdate(
            segmentID: "seg-10",
            text: "今天我們來介紹",
            isFinal: false
        ))
        XCTAssertEqual(v1.action, .stay(reason: .awaitingSentenceEnd))
        XCTAssertEqual(matcher.currentIndex, 0)

        let v2 = matcher.process(RecognitionUpdate(
            segmentID: "seg-10",
            text: "今天我們來介紹語音提詞系統",
            isFinal: false
        ))
        XCTAssertEqual(v2.action, .advanceTo(index: 1, kind: .completedCurrent))
        XCTAssertEqual(matcher.currentIndex, 1)

        // Repeated volatile update on same segmentID must NOT advance sentence 1
        let v3 = matcher.process(RecognitionUpdate(
            segmentID: "seg-10",
            text: "今天我們來介紹語音提詞系統",
            isFinal: false
        ))
        XCTAssertEqual(v3.action, .stay(reason: .alreadyConsumedSegment))
        XCTAssertEqual(matcher.currentIndex, 1)

        // Final update with 1 slightly revised token in consumed prefix must NOT double-advance
        let f1 = matcher.process(RecognitionUpdate(
            segmentID: "seg-10",
            text: "今天我門來介紹語音提詞系統",
            isFinal: true
        ))
        XCTAssertEqual(f1.action, .stay(reason: .alreadyConsumedSegment))
        XCTAssertEqual(matcher.currentIndex, 1)
    }

    func testMidSentencePauseThenResumingAcrossSegments() {
        let script = """
        各位同仁大家好，今天很高興能和大家一起討論這個專案的架構設計。
        我們進入下一個章節。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        let part1 = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "各位同仁大家好今天很高興",
            isFinal: true
        ))
        XCTAssertEqual(part1.action, .stay(reason: .awaitingSentenceEnd))
        XCTAssertEqual(matcher.currentIndex, 0)

        let part2 = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "能和大家一起討論這個專案的架構設計",
            isFinal: true
        ))
        XCTAssertEqual(part2.action, .advanceTo(index: 1, kind: .completedCurrent))
        XCTAssertEqual(matcher.currentIndex, 1)
    }

    func testShortOffScriptDigressionDoesNotBreakMatching() {
        let script = """
        歡迎參加今天的技術分享會。
        我們直接開始看架構圖。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        // Off-script remark alone
        let offScript = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "不好意思我先喝口水調整一下麥克風",
            isFinal: true
        ))
        XCTAssertEqual(offScript.action, .stay(reason: .uncertainOrOffScript))
        XCTAssertEqual(matcher.currentIndex, 0)

        // Leading digression followed by the actual sentence
        let resumed = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "好的沒問題那我們開始歡迎參加今天的技術分享會",
            isFinal: true
        ))
        XCTAssertEqual(resumed.action, .advanceTo(index: 1, kind: .completedCurrent))
        XCTAssertEqual(matcher.currentIndex, 1)
    }

    func testRepeatPreviousSentenceIsSuppressed() {
        let script = """
        首先感謝大家的參與和支持。
        接下來請看今年度的營收表現。
        最後我們看明年的展望。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        _ = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "首先感謝大家的參與和支持",
            isFinal: true
        ))
        XCTAssertEqual(matcher.currentIndex, 1)

        // Speaker repeats sentence 0 while cursor is on sentence 1
        let repeated = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "首先感謝大家的參與和支持",
            isFinal: true
        ))
        XCTAssertEqual(repeated.action, .stay(reason: .repeatedPreviousSentence))
        XCTAssertEqual(matcher.currentIndex, 1)

        // Continuing to sentence 1 works normally
        let next = matcher.process(RecognitionUpdate(
            segmentID: "seg-3",
            text: "接下來請看今年度的營收表現",
            isFinal: true
        ))
        XCTAssertEqual(next.action, .advanceTo(index: 2, kind: .completedCurrent))
        XCTAssertEqual(matcher.currentIndex, 2)
    }

    func testNearbyLookaheadJumpsCompletedAndStarted() {
        let script = """
        第一句開場白先跟大家問好。
        第二句介紹今天的主題背景。
        第三句說明系統效能與延遲表現非常穩定可靠。
        第四句感謝大家的聆聽。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        // Jump over index 0 directly by completing index 1 -> moves to index 2
        let jump1 = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "第二句介紹今天的主題背景",
            isFinal: true
        ))
        XCTAssertEqual(jump1, MatchDecision(
            previousIndex: 0,
            currentIndex: 2,
            isCompleted: false,
            action: .advanceTo(index: 2, kind: .jumpedNearbyCompleted)
        ))

        // Reset to 0, then jump across 2 sentences to index 2 by starting it (without tail anchor)
        matcher.resetToStart()
        let jump2Start = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "第三句說明系統效能與延遲表現非常",
            isFinal: false
        ))
        XCTAssertEqual(jump2Start, MatchDecision(
            previousIndex: 0,
            currentIndex: 2,
            isCompleted: false,
            action: .advanceTo(index: 2, kind: .jumpedNearbyStarted)
        ))

        // Finishing the same segmentID should complete index 2 and move to index 3
        let jump2Finish = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "第三句說明系統效能與延遲表現非常穩定可靠",
            isFinal: true
        ))
        XCTAssertEqual(jump2Finish, MatchDecision(
            previousIndex: 2,
            currentIndex: 3,
            isCompleted: false,
            action: .advanceTo(index: 3, kind: .completedCurrent)
        ))
    }

    func testFarJumpAndNoisyMatchRejected() {
        let script = """
        第零句我們從頭開始說明。
        第一句談市場背景。
        第二句談產品定位。
        第三句談使用者回饋。
        第四句談技術架構的細節與實作方式。
        第五句總結今天所有的重點內容。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        // Sentence 4 is > 3 sentences ahead (index 4 > 0 + 3): must NOT jump
        let farJump = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "第四句談技術架構的細節與實作方式",
            isFinal: true
        ))
        XCTAssertEqual(farJump.action, .stay(reason: .uncertainOrOffScript))
        XCTAssertEqual(matcher.currentIndex, 0)

        // Noisy partial overlap with nearby sentence 1 (only 2 matching tokens) must NOT jump
        let noisy = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "剛才講到市場背景的一些雜訊測試",
            isFinal: true
        ))
        XCTAssertEqual(noisy.action, .stay(reason: .uncertainOrOffScript))
        XCTAssertEqual(matcher.currentIndex, 0)
    }

    func testMixedChineseAndEnglishSentencesConfidentAndUncertain() {
        let script = """
        我們使用 SwiftUI 與 SpeechAnalyzer 來打造低 Latency 的即時提詞器。
        在 Zoom 與 Google Meet 分享螢幕時可以使用全域快捷鍵隱藏。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        // Uncertain partial without ending
        let uncertain = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "我們使用 swiftui",
            isFinal: false
        ))
        XCTAssertEqual(uncertain.action, .stay(reason: .uncertainOrOffScript))
        XCTAssertEqual(matcher.currentIndex, 0)

        // Confident mixed-language match
        let confident = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "我們使用 swiftui 與 speechanalyzer 來打造低 latency 的即時提詞器",
            isFinal: true
        ))
        XCTAssertEqual(confident.action, .advanceTo(index: 1, kind: .completedCurrent))
        XCTAssertEqual(matcher.currentIndex, 1)
    }

    func testLockedCursorFreezingAndStaleEpochRejection() {
        let script = """
        第一句測試鎖定功能。
        第二句測試解除鎖定後繼續。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))
        let preLockEpoch = matcher.sessionEpoch

        // Final partial speech before hiding/locking (buffered in unconsumedFinalizedTokens)
        let preHide = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "第一句測試",
            isFinal: true
        ), epoch: preLockEpoch)
        XCTAssertEqual(preHide.action, .stay(reason: .awaitingSentenceEnd))

        // Hide / pause locks the matcher and increments sessionEpoch
        matcher.setLocked(true)
        let lockedEpoch = matcher.sessionEpoch
        XCTAssertTrue(matcher.isLocked)
        XCTAssertGreaterThan(lockedEpoch, preLockEpoch)

        // Speech arriving while locked must freeze cursor
        let whileLocked = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "第一句測試鎖定功能",
            isFinal: true
        ), epoch: lockedEpoch)
        XCTAssertEqual(whileLocked.action, .stay(reason: .pausedOrLocked))
        XCTAssertEqual(matcher.currentIndex, 0)

        // Unlock / resume increments epoch again and must NOT replay cleared pre-hide partial speech
        matcher.setLocked(false)
        let resumedEpoch = matcher.sessionEpoch
        XCTAssertFalse(matcher.isLocked)
        XCTAssertGreaterThan(resumedEpoch, lockedEpoch)

        let secondHalfOnly = matcher.process(RecognitionUpdate(
            segmentID: "seg-after-resume",
            text: "鎖定功能",
            isFinal: true
        ), epoch: resumedEpoch)
        XCTAssertEqual(secondHalfOnly.action, .stay(reason: .awaitingSentenceEnd))
        XCTAssertEqual(matcher.currentIndex, 0)

        // Delayed callback carrying stale pre-hide epoch is rejected
        let stale = matcher.process(RecognitionUpdate(
            segmentID: "seg-2",
            text: "第一句測試鎖定功能",
            isFinal: true
        ), epoch: preLockEpoch)
        XCTAssertEqual(stale.action, .stay(reason: .pausedOrLocked))
        XCTAssertEqual(matcher.currentIndex, 0)

        // Current epoch with full sentence succeeds
        let current = matcher.process(RecognitionUpdate(
            segmentID: "seg-3",
            text: "第一句測試鎖定功能",
            isFinal: true
        ), epoch: resumedEpoch)
        XCTAssertEqual(current.action, .advanceTo(index: 1, kind: .completedCurrent))
    }

    func testContinuousTwoSentencesInOneUtteranceAndManualControls() {
        let script = """
        第一句很短。
        第二句也很短。
        第三句收尾了。
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        let both = matcher.process(RecognitionUpdate(
            segmentID: "seg-1",
            text: "第一句很短第二句也很短",
            isFinal: true
        ))
        XCTAssertEqual(both.previousIndex, 0)
        XCTAssertEqual(both.currentIndex, 2)
        XCTAssertEqual(both.action, .advanceTo(index: 2, kind: .completedCurrent))

        XCTAssertEqual(matcher.stepPrevious(), 1)
        XCTAssertEqual(matcher.stepNext(), 2)
        XCTAssertEqual(matcher.jumpTo(99), 2)
        XCTAssertEqual(matcher.jumpTo(-5), 0)

        matcher.loadScript("")
        let emptyDecision = matcher.process(RecognitionUpdate(segmentID: "s", text: "hi", isFinal: true))
        XCTAssertEqual(emptyDecision.action, .stay(reason: .emptyScript))
    }

    func testEnglishContractionsAndSpokenFormsMatchCleanly() {
        let script = """
        Hi, I'm Felix.
        It's clear I've improved, and I'd say that's important.
        We're confident they're ready, so let's not wait.
        You're right we don't quit, can't fail, and won't stop.
        It isn't hard if it doesn't lag and didn't stall, and we haven't missed 65 per cent.
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        let d1 = matcher.process(RecognitionUpdate(
            segmentID: "c1",
            text: "Hi I am Felix",
            isFinal: false
        ))
        XCTAssertEqual(d1.action, .advanceTo(index: 1, kind: .completedCurrent))

        let d2 = matcher.process(RecognitionUpdate(
            segmentID: "c2",
            text: "It is clear I have improved and I would say that is important",
            isFinal: false
        ))
        XCTAssertEqual(d2.action, .advanceTo(index: 2, kind: .completedCurrent))

        let d3 = matcher.process(RecognitionUpdate(
            segmentID: "c3",
            text: "We are confident they are ready so let us not wait",
            isFinal: true
        ))
        XCTAssertEqual(d3.action, .advanceTo(index: 3, kind: .completedCurrent))

        let d4 = matcher.process(RecognitionUpdate(
            segmentID: "c4",
            text: "You are right we do not quit cannot fail and will not stop",
            isFinal: true
        ))
        XCTAssertEqual(d4.action, .advanceTo(index: 4, kind: .completedCurrent))

        let d5 = matcher.process(RecognitionUpdate(
            segmentID: "c5",
            text: "It is not hard if it does not lag and did not stall and we have not missed sixty five percent",
            isFinal: true
        ))
        XCTAssertEqual(d5.action, .completeScript)
    }

    func testEnglishNumberWordsAndDigitEquivalence() {
        let script = """
        I'm 28 years old and started about eight years ago.
        Three or four teams brought in 1.5 million US dollars.
        We reached 65 per cent repeat rate and cut prep time by 80 per cent across 100 demos.
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        let d1 = matcher.process(RecognitionUpdate(
            segmentID: "n1",
            text: "I am twenty eight years old and started about 8 years ago",
            isFinal: false
        ))
        XCTAssertEqual(d1.action, .advanceTo(index: 1, kind: .completedCurrent))

        let d2 = matcher.process(RecognitionUpdate(
            segmentID: "n2",
            text: "3 or 4 teams brought in one point five million US dollars",
            isFinal: true
        ))
        XCTAssertEqual(d2.action, .advanceTo(index: 2, kind: .completedCurrent))

        let d3 = matcher.process(RecognitionUpdate(
            segmentID: "n3",
            text: "We reached sixty five percent repeat rate and cut prep time by eighty percent across one hundred demos",
            isFinal: true
        ))
        XCTAssertEqual(d3.action, .completeScript)
    }

    func testRealWorldProperNounTailMisrecognitionAndResilientAnchor() {
        let script = """
        Hi, I'm Felix.
        I'm 28 years old, from Taichung, Taiwan, and I graduated with an engineering degree from Da Yeh University.
        About eight years ago, I started at UMC as an engineer.
        That's why I'm interested in TSI.
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        XCTAssertEqual(
            matcher.process(RecognitionUpdate(segmentID: "p1", text: "Hi I am Felix", isFinal: false)).action,
            .advanceTo(index: 1, kind: .completedCurrent)
        )

        // Tail proper noun "Da Yeh University" misrecognized as "dayeh university"
        let d2 = matcher.process(RecognitionUpdate(
            segmentID: "p2",
            text: "I'm twenty eight years old from Taichung Taiwan and I graduated with an engineering degree from dayeh university",
            isFinal: true
        ))
        XCTAssertEqual(d2.action, .advanceTo(index: 2, kind: .completedCurrent))

        // Proper noun "UMC" spoken/transcribed slightly off ("u m c")
        let d3 = matcher.process(RecognitionUpdate(
            segmentID: "p3",
            text: "About 8 years ago I started at u m c as an engineer",
            isFinal: true
        ))
        XCTAssertEqual(d3.action, .advanceTo(index: 3, kind: .completedCurrent))

        // Proper noun "TSI" at end misrecognized ("tci") while overall sentence matched well
        let d4 = matcher.process(RecognitionUpdate(
            segmentID: "p4",
            text: "That is why I'm interested in tci",
            isFinal: true
        ))
        XCTAssertEqual(d4.action, .completeScript)
    }

    func testNextSentencePrefixTransitionPreservesNextPrefixAndAvoidsFalseOverlap() {
        let script = """
        I want to walk through our architecture and latency choices carefully.
        I want to share how our deployment works in production.
        """
        let matcher = TeleprompterMatcher(sentences: ScriptSegmenter.segment(script))

        // Partial start of sentence 0 sharing "I want to" with sentence 1 must NOT prematurely jump
        let early = matcher.process(RecognitionUpdate(
            segmentID: "s1",
            text: "I want to walk through",
            isFinal: false
        ))
        XCTAssertEqual(early.action, .stay(reason: .awaitingSentenceEnd))
        XCTAssertEqual(matcher.currentIndex, 0)

        // Suppose tail of sentence 0 ("and latency choices carefully") was garbled,
        // and speaker continues directly into prefix of sentence 1 ("I want to share").
        let transition = matcher.process(RecognitionUpdate(
            segmentID: "s1",
            text: "I want to walk through our architecture blah foo bar I want to share",
            isFinal: false
        ))
        XCTAssertEqual(transition.action, .advanceTo(index: 1, kind: .completedCurrent))
        XCTAssertEqual(matcher.currentIndex, 1)

        // Finishing sentence 1 on the same segmentID should use the preserved "I want to share" prefix and complete!
        let finish = matcher.process(RecognitionUpdate(
            segmentID: "s1",
            text: "I want to walk through our architecture blah foo bar I want to share how our deployment works in production",
            isFinal: true
        ))
        XCTAssertEqual(finish.action, .completeScript)
        XCTAssertTrue(matcher.isCompleted)
    }
}
