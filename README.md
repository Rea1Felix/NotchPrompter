# 語音提詞器（NotchPrompter）

原生 macOS 26.0+（Swift 6.0 / SwiftUI / AppKit / Apple SpeechAnalyzer）動態島融合式語音提詞器，預設與 MacBook Pro 螢幕瀏海無縫融合，搭配無接縫 4 層稜鏡霓虹發光邊框與非搶焦懸浮視窗（`NSPanel` `.nonactivatingPanel`），讓你在簡報與視訊會議中自然對齊鏡頭，且不搶奪前景 App 焦點。

## 核心特色

- **Apple 原生瀏海融合與拖曳分離／磁吸回位**：
  - 在具瀏海的 MacBook 上直接貼齊頂部邊框，以凹弧肩角與硬體瀏海融為一體，並自動將狀態與句數分置於瀏海左右兩側（**瀏海後方零遮擋**）。
  - 滑鼠按住卡片背景向下或向旁拖曳即可自動分離為圓角懸浮窗；拖回瀏海附近放開則平滑磁吸回貼齊狀態。
  - 外接或無瀏海螢幕自動置中於頂部選單列下方，也可隨時點擊「回到瀏海下方」重設。
- **無接縫 4 層稜鏡霓虹發光邊框（Prismatic Glow）**：
  - 720 取樣環狀光譜與 `24 / 9 / 2 / 0 px` 四層柔光疊加（支援「關閉 / 柔和 / 標準 / 鮮明」四段強度調整），於語音跟讀中隨麥克風音量與換句即時脈動。
  - `56pt` 透明光暈區域完全穿透滑鼠點擊（`hitTest` 僅限卡片本體），不阻擋底下的簡報與會議操作；滑鼠移入卡片才顯示半透明玻璃控制列（Hover Dock）。
- **裝置端即時語音跟讀與所見即所得工作室介面**：
  - 採用 macOS 26 `SpeechAnalyzer` 與 `SpeechTranscriber` 在裝置端即時辨識與對齊句進度（支援繁體中文 `zh-TW`、英文 `en-US`、中英夾雜術語，並容錯英文縮寫、數字詞與句尾專有名詞變異）。
  - 主視窗整合頂部可點擊權限／模型檢查膠囊、編輯／分句雙模式、`.txt` / `.md` 純文字匯入與拖放、點擊跳句，以及即時同步字級、寬度、發光與瀏海形態的預覽卡。
- **完全記憶體內處理（零落地隱私保護）**：
  - 麥克風音訊、講稿內容與即時辨識結果皆僅保留於記憶體中，**不寫入磁碟、不存入 `UserDefaults`、不輸出至 `print` / `NSLog` / `os.Logger`**。
- **跨 App 全域快捷鍵一鍵隱藏／顯示（免輔助使用權限）**：
  - 使用 Carbon `RegisterEventHotKey` 註冊全域快捷鍵（預設 **`⌃⇧H`**，可切換 **`⌃⌥H`** 或 **`⌘⇧\`**），無需輔助使用權限即可在任何前景 App 切換提詞視窗隱藏與恢復顯示。

## 環境需求與建置啟動

- **系統**：macOS 26.0 或以上版本
- **開發工具**：Xcode（支援 macOS 26.0+ SDK 與 Swift 6.0）

```bash
# 建置主程式
xcodebuild build \
  -project /Volumes/512GB/AGY/NotchPrompter/NotchPrompter.xcodeproj \
  -scheme NotchPrompter \
  -configuration Debug \
  -derivedDataPath /Volumes/512GB/AGY/NotchPrompter/.derivedData

# 啟動應用程式
open /Volumes/512GB/AGY/NotchPrompter/.derivedData/Build/Products/Debug/NotchPrompter.app
```

或直接以 Xcode 開啟 `/Volumes/512GB/AGY/NotchPrompter/NotchPrompter.xcodeproj` 後按下 `⌘R` 執行。

## 權限與離線語言模型

1. **麥克風權限**：首次啟用「開始語音跟讀」或點擊頂部橘色「麥克風：點此授權」膠囊時會請求麥克風存取；若曾拒絕，可點擊「開啟系統設定」重新授權，或先使用「手動提詞」。
2. **離線語音模型**：頂部狀態膠囊會即時顯示目前語言的離線模型狀態；若需下載，直接點擊「下載 離線模型」即可於 App 內追蹤進度。
3. **免輔助使用權限**：全域隱藏／顯示快捷鍵透過 Carbon API 註冊，無需開啟輔助使用權限。

## 跨 App 隱藏／顯示與恢復流程

1. 開始提詞後切回 Keynote、PowerPoint、Zoom、Google Meet 或瀏覽器，提詞窗不會搶奪鍵盤焦點。
2. 滑鼠移入提詞卡片本體會展開控制列（`上一句`、`暫停/繼續`、`下一句`、`縮小/放大字體`、`回到瀏海下方`、`隱藏`），移開即自動收合。
3. 在任何前景 App 按下 **`⌃⇧H`**（或您選擇的組合鍵）會立即鎖定游標、隱藏提詞窗並停止麥克風收音，保留句數與位置。
4. **再次按下 `⌃⇧H`**（或從頂部選單列點擊 **語音提詞器圖示 ＞ 顯示提詞窗**），會在原位置與原句數以**「已暫停」狀態**恢復顯示，點擊暫停膠囊或控制列即可繼續跟讀，同時不搶奪前景 App 焦點。

## 螢幕分享重要提醒

> **分享整個桌面（Entire Screen）前，請務必先按下 `⌃⇧H` 隱藏提詞視窗！**
>
> 或建議於視訊會議軟體中只分享「單一簡報視窗」。「進階選項」中的「輔助：嘗試對螢幕擷取隱藏」並非所有會議軟體皆支援，全桌面分享前仍請以全域快捷鍵隱藏／顯示為準。

## 執行單元測試

```bash
xcodebuild test \
  -project /Volumes/512GB/AGY/NotchPrompter/NotchPrompter.xcodeproj \
  -scheme NotchPrompter \
  -configuration Debug \
  -only-testing:NotchPrompterTests
```
