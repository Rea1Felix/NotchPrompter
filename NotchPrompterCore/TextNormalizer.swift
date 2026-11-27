import Foundation

public enum TextNormalizer {
    private static let traditionalToSimplifiedTransform = StringTransform(rawValue: "Traditional-Simplified")

    private static let variantMap: [Character: Character] = [
        "臺": "台",
        "裏": "里",
        "裡": "里",
        "爲": "为",
        "為": "为",
        "著": "着",
        "羣": "群",
        "峯": "峰",
        "綫": "线",
        "啓": "启",
        "衞": "卫",
        "衛": "卫",
        "佔": "占",
        "週": "周",
        "佈": "布",
        "遊": "游",
        "夠": "够",
        "麵": "面",
        "菸": "烟",
        "藥": "药",
        "匯": "汇",
        "彙": "汇",
        "證": "证",
        "証": "证",
        "鑑": "鉴",
        "鑒": "鉴",
        "製": "制",
        "複": "复",
        "覆": "复",
        "準": "准",
        "決": "决",
        "況": "况",
        "涼": "凉",
        "衝": "冲",
        "淨": "净",
        "牠": "他",
        "她": "他",
        "它": "他"
    ]

    public static func normalizeString(_ text: String) -> String {
        guard !text.isEmpty else { return "" }

        let halfwidth = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        let simplified = halfwidth.applyingTransform(traditionalToSimplifiedTransform, reverse: false) ?? halfwidth
        let lowered = simplified.lowercased()

        var result = String()
        result.reserveCapacity(lowered.count)
        for character in lowered {
            result.append(variantMap[character] ?? character)
        }
        return result
    }

    public static func normalizeToTokens(_ text: String) -> [String] {
        let normalized = normalizeString(text)
        guard !normalized.isEmpty else { return [] }

        var tokens: [String] = []
        var asciiBuffer = String()

        func flushASCIIBuffer() {
            if !asciiBuffer.isEmpty {
                tokens.append(asciiBuffer)
                asciiBuffer.removeAll(keepingCapacity: true)
            }
        }

        for scalar in normalized.unicodeScalars {
            let value = scalar.value
            let isLowerASCIIAlpha = value >= 0x61 && value <= 0x7A
            let isASCIIDigit = value >= 0x30 && value <= 0x39

            if isLowerASCIIAlpha || isASCIIDigit {
                asciiBuffer.unicodeScalars.append(scalar)
            } else {
                flushASCIIBuffer()
                if scalar.properties.isIdeographic {
                    tokens.append(String(scalar))
                }
            }
        }
        flushASCIIBuffer()

        return tokens
    }
}
