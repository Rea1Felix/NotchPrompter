import NotchPrompterCore

/// Built-in sample scripts matching deliverable verification scenarios.
public enum SampleScriptPreset: String, CaseIterable, Identifiable, Sendable {
    case traditionalChinese
    case english
    case mixedTerms

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .traditionalChinese:
            return "繁中測試稿"
        case .english:
            return "英文測試稿"
        case .mixedTerms:
            return "中英夾雜測試稿"
        }
    }

    public var language: RecognitionLanguage {
        switch self {
        case .traditionalChinese, .mixedTerms:
            return .traditionalChineseTW
        case .english:
            return .englishUS
        }
    }

    public var text: String {
        switch self {
        case .traditionalChinese:
            return """
            大家好，今天要分享的是即時語音提詞器的設計與實作。
            這套工具會在螢幕瀏海下方顯示目前的講稿，幫助演講者維持自然的視線。
            透過裝置端的語音辨識引擎，系統能夠即時追蹤目前朗讀到哪一句。
            如果演講中途臨時需要補充幾句說明，提詞器也會保持穩定不亂跳。
            當你需要分享整個桌面畫面時，只要按下快捷鍵就能立刻隱藏提詞視窗。
            感謝大家的聆聽，接下來我們進入實際的系統展示環節。
            """
        case .english:
            return """
            Hello everyone, today we are introducing a notch teleprompter built natively for macOS.
            The floating window stays right beneath the camera notch so you can maintain natural eye contact.
            Using on-device speech recognition, the script advances smoothly as you finish each sentence.
            All audio buffers and transcripts remain strictly in memory and are never written to disk.
            Before sharing your entire desktop in a meeting, press the global shortcut to hide the overlay immediately.
            Thank you for your attention, and let us walk through a live demonstration now.
            """
        case .mixedTerms:
            return """
            今天我們要展示如何用 SwiftUI 打造低干擾的桌面提詞器介面。
            底層採用 Apple 的 SpeechAnalyzer 在裝置端進行即時語音對齊。
            為了降低整體 Latency，我們在音訊串流與句尾判斷之間做了細緻的緩衝控制。
            無論是在 Zoom 會議簡報，或是使用 WebRTC 進行線上直播，視線都能自然對準鏡頭。
            當畫面需要切換到全螢幕簡報時，全域快捷鍵可以立即把提詞視窗隱藏起來。
            以上是這次技術架構的重點分享，歡迎大家提出問題一起討論。
            """
        }
    }
}
