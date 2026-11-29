# 語音提詞器（NotchPrompter）

原生 macOS 26.0+（Swift 6.0 / SwiftUI / AppKit / Apple SpeechAnalyzer / Metal）動態島融合式語音提詞器，預設貼合 MacBook Pro 螢幕瀏海並以非搶焦懸浮視窗（`NSPanel` `.nonactivatingPanel`）呈現，讓你在簡報與視訊會議中自然對準鏡頭，同時保持前景簡報或會議軟體焦點不中斷。

## 核心特色

- **原生瀏海融合與拖曳分離／磁吸回位**：
  - 在具瀏海的 MacBook 上貼齊螢幕頂部邊框，以凹弧肩角與硬體瀏海融為一體，並將狀態與句數分置於瀏海左右兩側（**瀏海後方零遮擋**）。
  - 無論調整為何種視窗高度，提詞文字始終**固定緊貼於鏡頭／瀏海正下方頂端對齊**，確保視線穩定對準攝影機鏡頭。
  - 按住卡片背景向下或向旁拖曳即可平滑分離為圓角懸浮窗；拖回瀏海附近放開則自動磁吸貼齊。
  - 外接或無瀏海螢幕會置中對齊選單列下方，也能隨時從選單列點擊「回到瀏海下方」重設。
- **黑曜石與液態玻璃工作室介面（Obsidian Hardware + Liquid-Glass UI）**：
  - 採無邊框原生標題列整合佈局（`MainWindowHeaderBar`），紅綠燈視窗按鈕貼齊工作室頂列，中央集中配置麥克風、離線模型就緒與重檢控制台。
  - 提供 6 支可點擊/拖曳即時回饋的 Metal 折射液態玻璃參數滑桿（字體大小 `10–36 pt`、主稿寬度 `180–720 px`、視窗寬度 `460–1180 px`、視窗高度 `120–320 px` 搭配「自動／固定」開關、視窗透明度 `20%–100%`、發光邊框 `0%–100%`），配合即時 MacBook 瀏海預覽卡所見即所得調整。
  - 採用事件驅動更新與靜止暫停機制，主視窗待機 CPU 維持 **`0.0%` 左右**（零閒置空轉）。
- **三欄相機軸對齊閱讀與自動／固定高度切換**：
  - 支援「左側：上一段」與「右側：下一段」獨立開關，主閱讀區固定錨定於鏡頭下方中心軸並可獨立調整 `主稿寬度`（`180–720 px`），大幅減少朗讀時的水平眼球飄移。
  - 透過 `視窗高度` 右側「自動／固定」開關切換：**自動**（單句過長自動平滑增高並在回到短句時自動縮回原高）與**固定**（維持設定高度並自動等比縮小字級以完整容納長段）。
  - 提供「重置進度（`↺`）」於主視窗底部操作列、懸浮控制列（Hover Dock）與狀態列選單同步使用，隨時回到第 1 句。
- **單通道半透明黑曜石玻璃背景與 4 層稜鏡發光邊框（Metal Shaders SSOT）**：
  - 由單一來源 `MetalShaderRegistry` 載入編譯後的 `default.metallib`（包含 `prismaticGlow`、`prismaticGlowUnder`、`prismaticGlowOver`、`prismaticGlowUnified` 與 `liquidGlassThumb` 共 5 個 `[[ stitchable ]]` 着色器）。
  - 支援 `20%–100%` 視窗背景透明度（`prismaticGlowUnified` 單通道透明遮罩合成，低於 `85%` 時自動增強文字讀寫陰影）與 `0%–100%` 連續發光強度（預設 `45%`）及獨立開關切換。
  - `40pt` 光暈溢位邊距對滑鼠完全透明穿透（`hitTest` 僅限提詞窗本體），滑鼠移入卡片才展開控制列，移開即自動收合。
- **裝置端即時語音對齊與零落地隱私保護**：
  - 採用 macOS 26 `SpeechAnalyzer` 與 `SpeechTranscriber` 在裝置端即時辨識與對齊句進度（支援繁體中文 `zh-TW`、英文 `en-US`、中英夾雜術語，並相容縮寫、英文數字與句尾專有名詞變異）。
  - 麥克風音訊、講稿內容與即時辨識文字皆僅留存於記憶體中，**不寫入磁碟、不存入 `UserDefaults` / `@AppStorage`、不輸出至 `print` / `NSLog` / `os.Logger`**。
- **跨 App 全域快捷鍵隱藏／顯示與上／下一句控制（免輔助使用權限）**：
  - 使用 Carbon `RegisterEventHotKey` 共用單一事件處理器註冊全域快捷鍵，免「輔助使用」權限亦不搶奪前景簡報焦點：
    - **隱藏／顯示提詞窗**：預設 **`⌃⇧H`**，可切換 **`⌃⌥H`** 或 **`⌘⇧\`**。
    - **上／下一句手動步進**：預設 **`⌃⇧←`／`⌃⇧→`**，可切換 **`⌃⇧↑`／`⌃⇧↓`** 或 **`⌃⌥←`／`⌃⌥→`**。

## 環境需求與建置啟動

- **系統**：macOS 26.0 或以上版本
- **開發工具**：Xcode（支援 macOS 26.0+ SDK 與 Swift 6.0 嚴格併發模式）

```bash
# 一鍵建置 Release 並安裝至 /Applications/NotchPrompter.app
./scripts/install_app.sh

# 啟動應用程式
open /Applications/NotchPrompter.app
```

或手動建置 Debug 版本／以 Xcode 開啟 `NotchPrompter.xcodeproj` 後按下 `⌘R` 執行：

```bash
xcodebuild build \
  -project NotchPrompter.xcodeproj \
  -scheme NotchPrompter \
  -configuration Debug \
  -derivedDataPath .derivedData
```

## 權限與離線語言模型

1. **麥克風權限**：首次啟動「開始語音跟讀」或點擊頂列控制台的授權提示時會請求麥克風存取；若曾拒絕，可點擊「開啟系統設定」重新授權，或改用「手動提詞」。
2. **離線語音模型**：頂部控制台即時顯示語言模型就緒狀態；若尚未安裝，可直接於 App 內點擊下載並檢視進度條。
3. **免輔助使用權限**：全域隱藏／顯示快捷鍵透過 Carbon API 註冊，無需開啟輔助使用權限。

## 跨 App 隱藏／顯示與恢復流程

1. 開始提詞後切回 Keynote、PowerPoint、Zoom、Google Meet 或瀏覽器，提詞窗不會搶奪前景鍵盤焦點。
2. 滑鼠移入提詞卡片本體會展開控制列（`上一句`、`暫停/繼續`、`下一句`、`縮小/放大字體`、`重置進度`、`隱藏`），移開即自動收合。
3. 在任何前景 App 按下 **`⌃⇧H`**（或自訂快捷鍵）會立即鎖定對齊游標、隱藏提詞窗並停止麥克風收音，保留句數與視窗位置。
4. **再次按下 `⌃⇧H`**（或從頂部選單列點擊 **語音提詞器圖示 ＞ 顯示提詞窗**），會在原位置與原句數以**「已暫停」狀態**恢復顯示，不會未經確認跳轉，同時保持前景 App 焦點。

## 螢幕分享重要提醒

> **分享整個桌面（Entire Screen）前，請務必先按下 `⌃⇧H` 隱藏提詞視窗！**
>
> 也建議於視訊會議軟體中只分享「單一簡報視窗」。「進階選項」中的「輔助：嘗試對螢幕擷取隱藏」並非所有擷取或會議軟體皆支援，全桌面分享前仍請以全域快捷鍵隱藏／顯示為準。

## 執行單元測試

```bash
xcodebuild test \
  -project NotchPrompter.xcodeproj \
  -scheme NotchPrompter \
  -configuration Debug \
  -derivedDataPath .derivedData \
  -only-testing:NotchPrompterTests
```

## 架構治理與自動化驗證

本專案採用單向依賴與單一事實來源（SSOT）架構，將純 Domain 演算法、裝置端語音管線、AppKit 非搶焦視窗與 Obsidian Liquid-Glass UI 清楚分層，並以腳本守門所有架構邊界、隱私零落地、檔案規模（`<= 650 LOC`）與建置測試品質：

```bash
# 快速靜態架構與隱私守門檢查（零日誌/零落地、依賴方向、禁用舊符號、LOC 上限、pbxproj 完整性）
./scripts/arch_check.sh

# 完整編譯與測試驗證（含靜態守門 + Debug/Release 0 警告建置 + Metal Shader 檢查 + 全部單元測試）
./scripts/arch_check.sh --build
```

完整架構說明與設計決策紀錄請參閱：

- [架構藍圖（ARCHITECTURE_MAP.md）](docs/architecture/ARCHITECTURE_MAP.md)
- [架構決策紀錄（ADR.md）](docs/architecture/ADR.md)
- [重構任務池（TASK_POOL.md）](docs/architecture/TASK_POOL.md)
- [演進進度追蹤（PROGRESS.md）](docs/architecture/PROGRESS.md)
