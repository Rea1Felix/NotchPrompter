import Carbon.HIToolbox
import Foundation

/// Presets for the global hide-teleprompter shortcut (registered via Carbon HIToolbox without Accessibility permission).
public enum HideHotKeyPreset: String, CaseIterable, Identifiable, Sendable {
    case controlShiftH
    case controlOptionH
    case commandShiftBackslash

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .controlShiftH:
            return "⌃⇧H"
        case .controlOptionH:
            return "⌃⌥H"
        case .commandShiftBackslash:
            return "⌘⇧\\"
        }
    }

    public var pickerLabel: String {
        switch self {
        case .controlShiftH:
            return "⌃⇧H（預設）"
        case .controlOptionH:
            return "⌃⌥H"
        case .commandShiftBackslash:
            return "⌘⇧\\"
        }
    }

    public var keyCode: UInt32 {
        switch self {
        case .controlShiftH, .controlOptionH:
            return UInt32(kVK_ANSI_H)
        case .commandShiftBackslash:
            return UInt32(kVK_ANSI_Backslash)
        }
    }

    public var carbonModifiers: UInt32 {
        switch self {
        case .controlShiftH:
            return UInt32(controlKey | shiftKey)
        case .controlOptionH:
            return UInt32(controlKey | optionKey)
        case .commandShiftBackslash:
            return UInt32(cmdKey | shiftKey)
        }
    }
}

public struct HotKeyRegistrationResult: Equatable, Sendable {
    public let isRegistered: Bool
    public let statusMessage: String

    public init(isRegistered: Bool, statusMessage: String) {
        self.isRegistered = isRegistered
        self.statusMessage = statusMessage
    }
}

@MainActor
private final class HotKeyDispatcher {
    static let shared = HotKeyDispatcher()

    private var handlers: [UInt32: @MainActor () -> Void] = [:]
    private var nextID: UInt32 = 1

    func registerHandler(_ handler: @escaping @MainActor () -> Void) -> UInt32 {
        let id = nextID
        nextID &+= 1
        if nextID == 0 {
            nextID = 1
        }
        handlers[id] = handler
        return id
    }

    func unregisterHandler(id: UInt32) {
        handlers.removeValue(forKey: id)
    }

    func dispatch(id: UInt32) {
        handlers[id]?()
    }
}

private final class CarbonHotKeyStorage: @unchecked Sendable {
    var hotKeyRef: EventHotKeyRef?
    var eventHandlerRef: EventHandlerRef?
    var registeredID: UInt32?

    func teardownCarbonHandles() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    deinit {
        teardownCarbonHandles()
        if let id = registeredID {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    HotKeyDispatcher.shared.unregisterHandler(id: id)
                }
            }
        }
    }
}

private func carbonHotKeyEventCallback(
    nextHandler: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event else {
        return OSStatus(eventNotHandledErr)
    }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, hotKeyID.signature == GlobalHotKeyManager.hotKeySignature else {
        return OSStatus(eventNotHandledErr)
    }

    let triggeredID = hotKeyID.id
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            HotKeyDispatcher.shared.dispatch(id: triggeredID)
        }
    }
    return noErr
}

/// Registers a system-wide Carbon hot key so the user can instantly hide the prompter
/// from any active application without requiring Accessibility permissions.
@MainActor
public final class GlobalHotKeyManager {
    nonisolated fileprivate static let hotKeySignature: OSType = 0x4E50_4854 // 'NPHT'

    private let storage = CarbonHotKeyStorage()

    public private(set) var currentPreset: HideHotKeyPreset?
    public private(set) var isRegistered: Bool = false

    public init() {}

    @discardableResult
    public func register(
        preset: HideHotKeyPreset,
        onTrigger: @escaping @MainActor () -> Void
    ) -> HotKeyRegistrationResult {
        unregister()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        var handlerRef: EventHandlerRef?
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            carbonHotKeyEventCallback,
            1,
            &eventType,
            nil,
            &handlerRef
        )
        guard installStatus == noErr, let handlerRef else {
            isRegistered = false
            currentPreset = preset
            return HotKeyRegistrationResult(
                isRegistered: false,
                statusMessage: "全域隱藏／顯示快捷鍵事件處理器安裝失敗（代碼 \(installStatus)），請改用選單列切換。"
            )
        }
        storage.eventHandlerRef = handlerRef

        let identifier = HotKeyDispatcher.shared.registerHandler(onTrigger)
        storage.registeredID = identifier

        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: identifier)
        var hotKeyRef: EventHotKeyRef?
        let registerStatus = RegisterEventHotKey(
            preset.keyCode,
            preset.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyNoOptions),
            &hotKeyRef
        )

        guard registerStatus == noErr, let hotKeyRef else {
            storage.teardownCarbonHandles()
            HotKeyDispatcher.shared.unregisterHandler(id: identifier)
            storage.registeredID = nil
            isRegistered = false
            currentPreset = preset
            return HotKeyRegistrationResult(
                isRegistered: false,
                statusMessage: "全域隱藏／顯示快捷鍵 \(preset.displayTitle) 註冊失敗（代碼 \(registerStatus)），可能與系統或其他軟體衝突，請嘗試切換其他組合鍵。"
            )
        }

        storage.hotKeyRef = hotKeyRef
        currentPreset = preset
        isRegistered = true
        return HotKeyRegistrationResult(
            isRegistered: true,
            statusMessage: "全域隱藏／顯示快捷鍵已啟用：\(preset.displayTitle)（無需輔助使用權限）"
        )
    }

    public func unregister() {
        storage.teardownCarbonHandles()
        if let id = storage.registeredID {
            HotKeyDispatcher.shared.unregisterHandler(id: id)
            storage.registeredID = nil
        }
        isRegistered = false
    }
}
