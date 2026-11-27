import NotchPrompterCore
import SwiftUI

/// Unified Obsidian native titlebar header housing the brand emblem,
/// centered microphone/model readiness console, and right telemetry strip.
struct MainWindowHeaderBar: View {
    let coordinator: TeleprompterCoordinator

    private let obsidianGreen = Color(red: 0.28, green: 0.88, blue: 0.56)
    private let obsidianAmber = Color(red: 0.99, green: 0.72, blue: 0.36)
    private let obsidianRed = Color(red: 0.98, green: 0.40, blue: 0.42)

    var body: some View {
        VStack(spacing: 0) {
            unifiedTopBar
            headerBottomSeam
        }
    }

    private var unifiedTopBar: some View {
        ZStack {
            // Centered machined Obsidian readiness console (Microphone | Model | Refresh)
            ObsidianHeaderConsole {
                microphoneHeaderSegment
                ObsidianHeaderDivider()
                speechModelHeaderSegment
                ObsidianHeaderDivider()
                ObsidianHeaderActionSegment(
                    horizontalPadding: 7,
                    helpText: "重新檢查麥克風與語音模型狀態"
                ) {
                    Task {
                        await coordinator.refreshPreflight()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.84))
                }
            }

            HStack(spacing: 10) {
                // Brand identity aligned directly alongside macOS traffic lights (x = 9..69)
                HStack(spacing: 8) {
                    ObsidianBrandEmblem(systemName: "sparkles", size: 22)

                    Text("語音提詞器")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.95))
                }

                Spacer(minLength: 12)

                // Right unified offline privacy & global hotkey telemetry console
                ObsidianHeaderConsole {
                    HStack(spacing: 4.5) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(obsidianGreen)
                        Text("裝置端離線")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(obsidianGreen.opacity(0.92))
                    }
                    .padding(.horizontal, 10)
                    .help("100% 裝置端離線辨識，音訊與講稿僅保留於記憶體，絕不寫入磁碟")

                    ObsidianHeaderDivider()

                    HStack(spacing: 4.5) {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.68))
                        Text(coordinator.hotKeyPreset.displayTitle)
                            .font(ObsidianGlassFont.slashedZeroMono(size: 10.5, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.90))
                    }
                    .padding(.horizontal, 10)
                    .help("全域快捷鍵：立即隱藏或恢復提詞窗（\(coordinator.hotKeyPreset.displayTitle)）")
                }
            }
            .padding(.leading, 82)
            .padding(.trailing, 20)
        }
        .frame(height: 36)
        .padding(.top, 1)
    }

    private var headerBottomSeam: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.black.opacity(0.75))
                .frame(height: 0.75)
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 0.5)
        }
    }

    @ViewBuilder
    private var microphoneHeaderSegment: some View {
        switch coordinator.preflight.microphone {
        case .authorized:
            headerLEDText(color: obsidianGreen, text: "麥克風就緒")

        case .notDetermined:
            ObsidianHeaderActionSegment(
                accentTint: obsidianAmber,
                horizontalPadding: 9,
                helpText: "點擊以請求系統麥克風存取權限"
            ) {
                Task {
                    await coordinator.requestMicrophonePermission()
                }
            } label: {
                HStack(spacing: 5) {
                    headerStatusLED(color: obsidianAmber)
                    Text("麥克風 · 點此授權")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(obsidianAmber)
                }
            }

        case .denied, .restricted:
            ObsidianHeaderActionSegment(
                accentTint: obsidianAmber,
                horizontalPadding: 9,
                helpText: "開啟 macOS 系統設定的麥克風隱私權限"
            ) {
                coordinator.openMicrophonePrivacySettings()
            } label: {
                HStack(spacing: 5) {
                    headerStatusLED(color: obsidianAmber)
                    Text("開啟系統設定")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(obsidianAmber)
                }
            }
        }
    }

    @ViewBuilder
    private var speechModelHeaderSegment: some View {
        switch coordinator.preflight.assetReadiness {
        case .checking:
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                Text("檢查模型…")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.78))
            }
            .padding(.horizontal, 10)

        case .ready(let localeID):
            HStack(spacing: 5) {
                headerStatusLED(color: obsidianGreen)
                Text("模型就緒")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.88))
                Text(localeID)
                    .font(ObsidianGlassFont.slashedZeroMono(size: 10, weight: .medium))
                    .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.68))
            }
            .padding(.horizontal, 10)

        case .needsDownload(let localeID):
            ObsidianHeaderActionSegment(
                accentTint: obsidianAmber,
                horizontalPadding: 9,
                helpText: "下載 \(localeID) 裝置端離線語音辨識模型"
            ) {
                Task {
                    await coordinator.downloadSelectedLanguageModel()
                }
            } label: {
                HStack(spacing: 5) {
                    headerStatusLED(color: obsidianAmber)
                    Text("下載 \(localeID) 模型")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(obsidianAmber)
                }
            }

        case .downloading(_, let progress):
            let eff = coordinator.isDownloadingModel ? coordinator.downloadProgress : progress
            let pct = Int((min(max(eff, 0), 1) * 100).rounded())
            HStack(spacing: 6) {
                ObsidianGlassProgressBar(fraction: min(max(eff, 0), 1), height: 3)
                    .frame(width: 44)
                Text("下載 \(pct)%")
                    .font(ObsidianGlassFont.slashedZeroMono(size: 10, weight: .medium))
                    .foregroundStyle(obsidianAmber)
            }
            .padding(.horizontal, 10)

        case .unsupportedDevice, .unsupportedLanguage:
            headerLEDText(color: obsidianAmber, text: "僅支援手動提詞")

        case .failed:
            headerLEDText(color: obsidianRed, text: "模型檢查失敗")
        }
    }

    private func headerLEDText(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            headerStatusLED(color: color)
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(ObsidianGlassPalette.emissiveIce.opacity(0.88))
        }
        .padding(.horizontal, 10)
    }

    private func headerStatusLED(color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 5.5, height: 5.5)
            .shadow(color: color.opacity(0.65), radius: 2.5)
    }
}
