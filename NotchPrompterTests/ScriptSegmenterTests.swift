import XCTest
import NotchPrompterCore

final class ScriptSegmenterTests: XCTestCase {
    func testTraditionalChineseAndEnglishSegmentation() {
        let script = """
        大家好，歡迎來到今天的簡報！這是我們的第一個重點；請問準備好了嗎？
        Welcome to the demo. Let's get started! Are you ready?
        """

        let sentences = ScriptSegmenter.segment(script)
        XCTAssertEqual(sentences.map(\.text), [
            "大家好，歡迎來到今天的簡報！",
            "這是我們的第一個重點；",
            "請問準備好了嗎？",
            "Welcome to the demo.",
            "Let's get started!",
            "Are you ready?"
        ])
        XCTAssertEqual(sentences.map(\.index), [0, 1, 2, 3, 4, 5])
    }

    func testDecimalsAndVersionsDoNotSplit() {
        let script = "目前系統為 macOS 26.0，圓周率約 3.14，請升級至 v2.1。下一段開始！Version 1.2.3 is ready. Moving on."
        let sentences = ScriptSegmenter.segment(script)

        XCTAssertEqual(sentences.map(\.text), [
            "目前系統為 macOS 26.0，圓周率約 3.14，請升級至 v2.1。",
            "下一段開始！",
            "Version 1.2.3 is ready.",
            "Moving on."
        ])
        XCTAssertEqual(sentences.map(\.index), [0, 1, 2, 3])
    }

    func testCommonEnglishAbbreviationsDoNotSplit() {
        let script = """
        Dr. Smith, Mr. Lin, Mrs. Chen, Ms. Wu, and Prof. Wang met Jr. and Sr. today.
        Compare Mac vs. PC in the U.S. and U.K. markets, e.g., laptops, i.e., portable tools, etc.
        After the bus. Final sentence!
        """
        let sentences = ScriptSegmenter.segment(script)

        XCTAssertEqual(sentences.map(\.text), [
            "Dr. Smith, Mr. Lin, Mrs. Chen, Ms. Wu, and Prof. Wang met Jr. and Sr. today.",
            "Compare Mac vs. PC in the U.S. and U.K. markets, e.g., laptops, i.e., portable tools, etc.",
            "After the bus.",
            "Final sentence!"
        ])
    }

    func testTrailingClosingQuotesAndBracketsAttached() {
        let script = "他說：「今天準時開始。」接著打開（附錄一。）然後說：『太棒了？！』He replied, \"Yes!\" [Done.] 《結尾》"
        let sentences = ScriptSegmenter.segment(script)

        XCTAssertEqual(sentences.map(\.text), [
            "他說：「今天準時開始。」",
            "接著打開（附錄一。）",
            "然後說：『太棒了？！』",
            "He replied, \"Yes!\"",
            "[Done.]",
            "《結尾》"
        ])
    }

    func testBlankLinesAndPunctuationOnlyFragmentsIgnoredAndReindexed() {
        let script = """

        ...
        ---

        第一句話。

        ？！；

        第二句話！
        """
        let sentences = ScriptSegmenter.segment(script)

        XCTAssertEqual(sentences.count, 2)
        XCTAssertEqual(sentences[0].index, 0)
        XCTAssertEqual(sentences[0].text, "第一句話。")
        XCTAssertEqual(sentences[1].index, 1)
        XCTAssertEqual(sentences[1].text, "第二句話！")
    }
}
