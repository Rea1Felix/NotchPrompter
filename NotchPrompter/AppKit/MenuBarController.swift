import AppKit
import Foundation

/// Owns the macOS status bar item and builds its dynamic Traditional Chinese menu
/// on demand without requiring the main window to stay open.
@MainActor
public final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private unowned let coordinator: TeleprompterCoordinator
    private let onOpenMainWindow: @MainActor () -> Void

    public init(
        coordinator: TeleprompterCoordinator,
        onOpenMainWindow: @escaping @MainActor () -> Void
    ) {
        self.coordinator = coordinator
        self.onOpenMainWindow = onOpenMainWindow
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            let symbol = NSImage(
                systemSymbolName: "rectangle.topthird.inset.filled",
                accessibilityDescription: "語音提詞器"
            ) ?? NSImage(
                systemSymbolName: "text.below.photo",
                accessibilityDescription: "語音提詞器"
            )
            symbol?.isTemplate = true
            button.image = symbol
            button.toolTip = "語音提詞器"
        }

        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu
        rebuildMenu()
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    public func rebuildMenu() {
        menu.removeAllItems()

        let statusRow = NSMenuItem(
            title: coordinator.menuBarStatusSummary,
            action: nil,
            keyEquivalent: ""
        )
        statusRow.isEnabled = false
        menu.addItem(statusRow)

        menu.addItem(.separator())

        if coordinator.isOverlayVisible {
            let hideItem = NSMenuItem(
                title: "隱藏提詞窗（\(coordinator.hotKeyPreset.displayTitle)）",
                action: #selector(hideOverlayAction),
                keyEquivalent: ""
            )
            hideItem.target = self
            menu.addItem(hideItem)
        } else {
            let showItem = NSMenuItem(
                title: "顯示提詞窗（\(coordinator.hotKeyPreset.displayTitle)）",
                action: #selector(showOverlayAction),
                keyEquivalent: ""
            )
            showItem.target = self
            showItem.isEnabled = !coordinator.sentences.isEmpty
            menu.addItem(showItem)
        }

        if coordinator.isVoiceFollowing && !coordinator.isPaused {
            let pauseItem = NSMenuItem(
                title: "暫停跟讀",
                action: #selector(pauseVoiceFollowAction),
                keyEquivalent: ""
            )
            pauseItem.target = self
            menu.addItem(pauseItem)
        } else {
            let resumeItem = NSMenuItem(
                title: "繼續語音跟讀",
                action: #selector(resumeVoiceFollowAction),
                keyEquivalent: ""
            )
            resumeItem.target = self
            resumeItem.isEnabled = !coordinator.sentences.isEmpty
            menu.addItem(resumeItem)
        }

        let resetProgressItem = NSMenuItem(
            title: "重置進度（回到第 1 句）",
            action: #selector(resetProgressAction),
            keyEquivalent: ""
        )
        resetProgressItem.target = self
        resetProgressItem.isEnabled = !coordinator.sentences.isEmpty
        menu.addItem(resetProgressItem)

        let prevSentenceItem = NSMenuItem(
            title: "上一句（\(coordinator.stepHotKeyPreset.previousTitle)）",
            action: #selector(stepPreviousAction),
            keyEquivalent: ""
        )
        prevSentenceItem.target = self
        prevSentenceItem.isEnabled = !coordinator.sentences.isEmpty && !(coordinator.currentIndex == 0 && !coordinator.isCompleted)
        menu.addItem(prevSentenceItem)

        let nextSentenceItem = NSMenuItem(
            title: "下一句（\(coordinator.stepHotKeyPreset.nextTitle)）",
            action: #selector(stepNextAction),
            keyEquivalent: ""
        )
        nextSentenceItem.target = self
        nextSentenceItem.isEnabled = !coordinator.sentences.isEmpty && !coordinator.isCompleted
        menu.addItem(nextSentenceItem)

        let resetPositionItem = NSMenuItem(
            title: "回到瀏海下方",
            action: #selector(resetPositionAction),
            keyEquivalent: ""
        )
        resetPositionItem.target = self
        menu.addItem(resetPositionItem)

        menu.addItem(.separator())

        let openMainItem = NSMenuItem(
            title: "開啟主視窗",
            action: #selector(openMainWindowAction),
            keyEquivalent: ""
        )
        openMainItem.target = self
        menu.addItem(openMainItem)

        let quitItem = NSMenuItem(
            title: "結束提詞器",
            action: #selector(quitAction),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func showOverlayAction() {
        coordinator.showOverlayFromMenuBar()
    }

    @objc private func hideOverlayAction() {
        coordinator.hideOverlay()
    }

    @objc private func pauseVoiceFollowAction() {
        coordinator.pauseVoiceFollow()
    }

    @objc private func resumeVoiceFollowAction() {
        coordinator.resumeVoiceFollow()
    }

    @objc private func resetProgressAction() {
        coordinator.resetToStart()
    }

    @objc private func stepPreviousAction() {
        coordinator.stepPrevious()
    }

    @objc private func stepNextAction() {
        coordinator.stepNext()
    }

    @objc private func resetPositionAction() {
        coordinator.resetOverlayPosition()
    }

    @objc private func openMainWindowAction() {
        onOpenMainWindow()
    }

    @objc private func quitAction() {
        coordinator.cleanupBeforeTermination()
        NSApp.terminate(nil)
    }
}
