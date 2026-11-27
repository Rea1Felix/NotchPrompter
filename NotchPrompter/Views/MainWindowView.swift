import NotchPrompterCore
import SwiftUI
import UniformTypeIdentifiers

/// Obsidian Hardware & Liquid-Glass studio workspace composing the header bar,
/// left script workspace, right live-preview & parameter pane, and bottom action dock.
public struct MainWindowView: View {
    @Bindable public var coordinator: TeleprompterCoordinator
    public let onRegisterOpenWindow: (@MainActor @escaping () -> Void) -> Void

    @Environment(\.openWindow) private var openWindow
    @State private var didPerformInitialPreflight = false
    @State private var isImporterPresented = false

    private let obsidianGreen = Color(red: 0.28, green: 0.88, blue: 0.56)
    private let obsidianAmber = Color(red: 0.99, green: 0.72, blue: 0.36)

    public init(
        coordinator: TeleprompterCoordinator,
        onRegisterOpenWindow: @escaping (@MainActor @escaping () -> Void) -> Void
    ) {
        self.coordinator = coordinator
        self.onRegisterOpenWindow = onRegisterOpenWindow
    }

    public var body: some View {
        ZStack {
            ObsidianStageBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                MainWindowHeaderBar(coordinator: coordinator)

                VStack(spacing: 12) {
                    HStack(alignment: .top, spacing: 14) {
                        ScriptWorkspacePane(
                            coordinator: coordinator,
                            isImporterPresented: $isImporterPresented
                        )
                        .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)

                        AppearanceControlPane(coordinator: coordinator)
                            .frame(minWidth: 420, idealWidth: 448, maxWidth: 472)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    bottomActionDock
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 14)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1020, minHeight: 740)
        .onAppear {
            onRegisterOpenWindow {
                openWindow(id: "main")
            }
            if !didPerformInitialPreflight {
                didPerformInitialPreflight = true
                Task {
                    await coordinator.refreshPreflight()
                }
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [
                .plainText,
                UTType(filenameExtension: "md") ?? .plainText
            ],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                coordinator.importPlainText(from: url)
            }
        }
    }

    // MARK: - Context-Aware Bottom Action Dock

    private var bottomActionDock: some View {
        let isActivelyListening = coordinator.isVoiceFollowing && !coordinator.isPaused
        let canResetProgress = !coordinator.sentences.isEmpty
            && (coordinator.currentIndex > 0 || coordinator.isCompleted)

        return ObsidianGlassCard(cornerRadius: 16, padding: 11) {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(statusIndicatorColor)
                        .frame(width: 7, height: 7)

                    Text(coordinator.statusMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 9) {
                    ObsidianGlassButton(
                        "重置進度",
                        systemImage: "arrow.counterclockwise",
                        role: .secondary,
                        isDisabled: !canResetProgress
                    ) {
                        coordinator.resetToStart()
                    }

                    if !coordinator.isSessionActive {
                        ObsidianGlassButton(
                            "手動提詞",
                            role: .secondary,
                            isDisabled: coordinator.sentences.isEmpty
                        ) {
                            coordinator.startManualPrompter()
                        }

                        GlowingAIActionButton(
                            title: "開始語音跟讀",
                            isActive: !coordinator.sentences.isEmpty,
                            isLoading: coordinator.isStartingVoice,
                            isDisabled: coordinator.sentences.isEmpty || coordinator.isStartingVoice || coordinator.isDownloadingModel,
                            glowIntensity: coordinator.appearance.glow.effectiveMultiplier
                        ) {
                            Task {
                                await coordinator.startVoicePrompter()
                            }
                        }
                        .padding(.leading, 3)
                    } else {
                        ObsidianGlassButton(
                            coordinator.isOverlayVisible ? "隱藏" : "顯示",
                            role: .secondary
                        ) {
                            coordinator.toggleOverlayVisibilityFromMainWindow()
                        }

                        ObsidianGlassButton(
                            "停止",
                            role: .destructive
                        ) {
                            coordinator.stopSession()
                        }

                        GlowingAIActionButton(
                            title: isActivelyListening ? "暫停跟讀" : "繼續語音跟讀",
                            isActive: !coordinator.sentences.isEmpty,
                            isLoading: coordinator.isStartingVoice,
                            isDisabled: coordinator.sentences.isEmpty || coordinator.isStartingVoice || coordinator.isDownloadingModel,
                            glowIntensity: coordinator.appearance.glow.effectiveMultiplier
                        ) {
                            if isActivelyListening {
                                coordinator.pauseVoiceFollow()
                            } else {
                                coordinator.resumeVoiceFollow()
                            }
                        }
                        .padding(.leading, 3)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var statusIndicatorColor: Color {
        if coordinator.isVoiceFollowing && !coordinator.isPaused {
            return obsidianGreen
        }
        if coordinator.isManualOnlyMode && !coordinator.isPaused {
            return ObsidianGlassPalette.emissiveIce
        }
        if coordinator.isPaused {
            return obsidianAmber
        }
        return Color.white.opacity(0.42)
    }
}
