import XCTest
import NotchPrompterCore

final class TextNormalizerTests: XCTestCase {
    func testTraditionalSimplifiedAndTaiwanVariants() {
        let traditional = "臺灣大學裡面的實驗室為了測試著許多新設備。"
        let simplified = "台湾大学里面的实验室为了测试着许多新设备。"

        XCTAssertEqual(
            TextNormalizer.normalizeToTokens(traditional),
            TextNormalizer.normalizeToTokens(simplified)
        )
        XCTAssertEqual(
            TextNormalizer.normalizeString("臺灣大學"),
            TextNormalizer.normalizeString("台湾大学")
        )
    }

    func testExplicitOrthographicVariantMappings() {
        let pairs: [(String, String)] = [
            ("臺北", "台北"),
            ("裏面", "里面"),
            ("裡面", "里面"),
            ("爲什麼", "为什么"),
            ("為什麼", "为什么"),
            ("看著", "看着"),
            ("羣體", "群体"),
            ("山峯", "山峰"),
            ("光綫", "光线"),
            ("啓動", "启动"),
            ("衞生", "卫生"),
            ("佔用", "占用"),
            ("週末", "周末"),
            ("公佈", "公布"),
            ("旅遊", "旅游"),
            ("足夠", "足够"),
            ("麵粉", "面粉"),
            ("香菸", "香烟"),
            ("藥物", "药物"),
            ("匯款", "汇款"),
            ("詞彙", "词汇"),
            ("證明", "证明"),
            ("保証", "保证"),
            ("鑑定", "鉴定"),
            ("鑒賞", "鉴赏"),
            ("製造", "制造"),
            ("重複", "重复"),
            ("重覆", "重复"),
            ("準備", "准备"),
            ("決定", "决定"),
            ("情況", "情况"),
            ("涼爽", "凉爽"),
            ("衝刺", "冲刺"),
            ("乾淨", "干净"),
            ("牠們", "他们"),
            ("她們", "他们"),
            ("它們", "他们")
        ]

        for (lhs, rhs) in pairs {
            XCTAssertEqual(
                TextNormalizer.normalizeToTokens(lhs),
                TextNormalizer.normalizeToTokens(rhs),
                "Expected \(lhs) and \(rhs) to normalize to identical tokens"
            )
        }
    }

    func testFullwidthCasePunctuationAndWhitespace() {
        let fullwidth = "Ｈｅｌｌｏ，　Ｗｏｒｌｄ！　ＳｗｉｆｔＵＩ　２６．０；"
        let halfwidth = "hello world swiftui 26 0"

        XCTAssertEqual(
            TextNormalizer.normalizeToTokens(fullwidth),
            ["hello", "world", "swiftui", "26", "0"]
        )
        XCTAssertEqual(
            TextNormalizer.normalizeToTokens(fullwidth),
            TextNormalizer.normalizeToTokens(halfwidth)
        )
    }

    func testChineseDigitsPreservedInNormalizer() {
        // Multi-character words containing "一" must NOT turn into digit "1".
        XCTAssertEqual(
            TextNormalizer.normalizeToTokens("一般情況"),
            ["一", "般", "情", "况"]
        )
        XCTAssertEqual(
            TextNormalizer.normalizeToTokens("第3點"),
            ["第", "3", "点"]
        )
        XCTAssertEqual(
            TextNormalizer.normalizeToTokens("第三點"),
            ["第", "三", "点"]
        )
        XCTAssertEqual(
            TextNormalizer.normalizeToTokens("〇一二兩"),
            ["〇", "一", "二", "两"]
        )
    }

    func testMixedChineseAndEnglishTokenization() {
        let input = "今天在 macOS 26.0 上使用 SwiftUI 與 SpeechAnalyzer 降低 Latency！"
        XCTAssertEqual(
            TextNormalizer.normalizeToTokens(input),
            ["今", "天", "在", "macos", "26", "0", "上", "使", "用", "swiftui", "与", "speechanalyzer", "降", "低", "latency"]
        )
    }

    func testEmptyAndPunctuationOnlyInput() {
        XCTAssertEqual(TextNormalizer.normalizeToTokens(""), [])
        XCTAssertEqual(TextNormalizer.normalizeToTokens("   \n\t  "), [])
        XCTAssertEqual(TextNormalizer.normalizeToTokens("。！？；.,?!;—…「」（）"), [])
    }
}
