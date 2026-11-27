import NotchPrompterCore
import SwiftUI
import UniformTypeIdentifiers

private enum ScriptPaneMode: String, CaseIterable, Identifiable {
    case edit
    case preview

    var id: String { rawValue }

    var title: String {
        switch self {
        case .edit: return "編輯"
        case .preview: return "分句"
        }
    }
}

/// Left script editor & sentence breakdown workspace inside an Obsidian Liquid-Glass housing.
struct ScriptWorkspacePane: View {
    @Bindable var coordinator: TeleprompterCoordinator
    @Binding var isImporterPresented: Bool

    @State private var scriptPaneMode: ScriptPaneMode = .edit
    @State private var isDropTargeted = false

    var body: some View {
        ObsidianGlassCard(cornerRadius: 16, padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                toolbarRow

                Group {
                    switch scriptPaneMode {
                    case .edit:
                        scriptTextEditorArea
                    case .preview:
                        sentencePreviewList
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                scriptFooterStrip
            }
        }
    }

    private var toolbarRow: some View {
        HStack(alignment: .center, spacing: 6) {
            ObsidianGlassSegmentedControl(
                selection: $coordinator.selectedLanguage,
                options: [.traditionalChineseTW, .englishUS],
                isCompact: true
            ) { language in
                language == .traditionalChineseTW ? "繁體中文" : "English"
            }
            .fixedSize()

            ObsidianGlassSegmentedControl(
                selection: $scriptPaneMode,
                options: ScriptPaneMode.allCases,
                isCompact: true
            ) { $0.title }
            .fixedSize()

            Spacer(minLength: 4)

            Menu {
                ForEach(SampleScriptPreset.allCases) { preset in
                    Button(preset.title) {
                        coordinator.loadSampleScript(preset)
                    }
                }
                Divider()
                Button("清空講稿", role: .destructive) {
                    coordinator.scriptText = ""
                }
            } label: {
                ObsidianGlassMenuChrome(isCompact: true) {
                    HStack(spacing: 5) {
                        Label("範本", systemImage: "text.book.closed")
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(ObsidianGlassPalette.emissiveSilver.opacity(0.65))
                    }
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)

            ObsidianGlassButton(
                ".txt/.md 匯入",
                systemImage: "doc.badge.plus",
                role: .secondary,
                isCompact: true
            ) {
                isImporterPresented = true
            }
        }
    }

    private var scriptTextEditorArea: some View {
        ObsidianRecessedWell(cornerRadius: 12, isHighlighted: isDropTargeted) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $coordinator.scriptText)
                    .font(.system(size: 13.5))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if coordinator.scriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("請輸入或貼上純文字講稿，或將 .txt / .md 檔案拖曳至此（僅保留於記憶體，不寫入磁碟）…")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.white.opacity(0.32))
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onDrop(of: [.fileURL, .utf8PlainText, .plainText], isTargeted: $isDropTargeted) { providers in
            handleScriptDrop(providers)
        }
    }

    private var sentencePreviewList: some View {
        ObsidianRecessedWell(cornerRadius: 12) {
            ScrollView {
                LazyVStack(spacing: 6) {
                    if coordinator.sentences.isEmpty {
                        Text("尚無可分句內容，請切換回「編輯」輸入講稿文字。")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .padding(.vertical, 32)
                    } else {
                        ForEach(coordinator.sentences) { sentence in
                            sentenceRow(for: sentence)
                        }
                    }
                }
                .padding(8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func sentenceRow(for sentence: ScriptSentence) -> some View {
        let isCurrent = !coordinator.isCompleted && coordinator.currentIndex == sentence.index
        return Button {
            coordinator.jumpToSentence(at: sentence.index)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(String(format: "%02d", sentence.index + 1))
                    .font(
                        ObsidianGlassFont.slashedZeroMono(
                            size: 11,
                            weight: isCurrent ? .semibold : .medium
                        )
                    )
                    .foregroundStyle(
                        isCurrent
                            ? ObsidianGlassPalette.emissiveIce
                            : Color.white.opacity(0.42)
                    )
                    .padding(.top, 2)

                Text(sentence.text)
                    .font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
                    .foregroundStyle(
                        isCurrent ? Color.white : Color.white.opacity(0.76)
                    )
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        isCurrent
                            ? LinearGradient(
                                colors: [
                                    ObsidianGlassPalette.backlightHigh.opacity(0.32),
                                    ObsidianGlassPalette.backlightLow.opacity(0.20)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [
                                    ObsidianGlassPalette.housingBottom.opacity(0.60),
                                    ObsidianGlassPalette.recessedBottom.opacity(0.60)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        isCurrent
                            ? ObsidianGlassPalette.emissiveSilver.opacity(0.60)
                            : ObsidianGlassPalette.innerBevel.opacity(0.55),
                        lineWidth: isCurrent ? 0.9 : 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var scriptFooterStrip: some View {
        let metrics = coordinator.scriptMetrics
        let durationLabel = metrics.estimatedSeconds == 0 ? "預估 0 秒" : "預估\(metrics.formattedDuration)"

        return HStack(spacing: 10) {
            Text("共 \(metrics.sentenceCount) 句 · \(metrics.characterCount + metrics.wordCount) 字詞 · \(durationLabel)")
                .font(ObsidianGlassFont.slashedZeroMono(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.62))

            Spacer()

            if coordinator.currentIndex > 0 || coordinator.isCompleted {
                ObsidianGlassButton("回到第 1 句", role: .secondary, isCompact: true) {
                    coordinator.resetToStart()
                }
            }
        }
    }

    private func handleScriptDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                    guard let data,
                          let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                    Task { @MainActor in
                        coordinator.importPlainText(from: url)
                    }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier) { data, _ in
                    guard let data,
                          let text = String(data: data, encoding: .utf8) else { return }
                    Task { @MainActor in
                        coordinator.scriptText = text
                    }
                }
                return true
            }
        }
        return false
    }
}
