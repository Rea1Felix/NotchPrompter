import AppKit
import SwiftUI

/// Application delegate that initializes the menu bar status item and global Carbon hotkey
/// immediately on launch and keeps the app alive when the main configuration window is closed.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    public let coordinator = TeleprompterCoordinator()
    private var menuBarController: MenuBarController?
    private var openMainWindowAction: (@MainActor () -> Void)?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        menuBarController = MenuBarController(coordinator: coordinator) { [weak self] in
            self?.openMainWindow()
        }

        Task { [weak self] in
            await self?.coordinator.refreshPreflight()
        }
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openMainWindow()
        }
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        coordinator.cleanupBeforeTermination()
    }

    public func registerOpenMainWindow(_ action: @escaping @MainActor () -> Void) {
        openMainWindowAction = action
    }

    public func openMainWindow() {
        NSApp.activate()
        openMainWindowAction?()
        if let mainWindow = NSApp.windows.first(where: { !($0 is PrompterPanel) && $0.canBecomeMain }) {
            mainWindow.makeKeyAndOrderFront(nil)
        }
    }
}

@main
struct NotchPrompterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("語音提詞器", id: "main") {
            MainWindowView(coordinator: appDelegate.coordinator) { action in
                appDelegate.registerOpenMainWindow(action)
            }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1020, height: 740)
    }
}
