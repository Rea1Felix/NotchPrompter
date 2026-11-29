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
        case .controlShiftH: return "⌃⇧H"
        case .controlOptionH: return "⌃⌥H"
        case .commandShiftBackslash: return "⌘⇧\\"
        }
    }

    public var pickerLabel: String {
        self == .controlShiftH ? "⌃⇧H（預設）" : displayTitle
    }

    public var keyCode: UInt32 {
        self == .commandShiftBackslash ? UInt32(kVK_ANSI_Backslash) : UInt32(kVK_ANSI_H)
    }

    public var carbonModifiers: UInt32 {
        switch self {
        case .controlShiftH: return UInt32(controlKey | shiftKey)
        case .controlOptionH: return UInt32(controlKey | optionKey)
        case .commandShiftBackslash: return UInt32(cmdKey | shiftKey)
        }
    }
}

/// Presets for global previous/next sentence stepping shortcuts (works across apps without stealing focus).
public enum StepHotKeyPreset: String, CaseIterable, Identifiable, Sendable {
    case controlShiftArrows
    case controlShiftVerticalArrows
    case controlOptionArrows

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .controlShiftArrows: return "⌃⇧←→"
        case .controlShiftVerticalArrows: return "⌃⇧↑↓"
        case .controlOptionArrows: return "⌃⌥←→"
        }
    }

    public var previousTitle: String {
        switch self {
        case .controlShiftArrows: return "⌃⇧←"
        case .controlShiftVerticalArrows: return "⌃⇧↑"
        case .controlOptionArrows: return "⌃⌥←"
        }
    }

    public var nextTitle: String {
        switch self {
        case .controlShiftArrows: return "⌃⇧→"
        case .controlShiftVerticalArrows: return "⌃⇧↓"
        case .controlOptionArrows: return "⌃⌥→"
        }
    }

    public var previousKeyCode: UInt32 {
        self == .controlShiftVerticalArrows ? UInt32(kVK_UpArrow) : UInt32(kVK_LeftArrow)
    }

    public var nextKeyCode: UInt32 {
        self == .controlShiftVerticalArrows ? UInt32(kVK_DownArrow) : UInt32(kVK_RightArrow)
    }

    public var carbonModifiers: UInt32 {
        self == .controlOptionArrows ? UInt32(controlKey | optionKey) : UInt32(controlKey | shiftKey)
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

private enum HotKeySlot: Hashable {
    case hide, stepPrevious, stepNext
}

@MainActor
private final class HotKeyDispatcher {
    static let shared = HotKeyDispatcher()

    private var handlers: [UInt32: @MainActor () -> Void] = [:]
    private var nextID: UInt32 = 1

    func registerHandler(_ handler: @escaping @MainActor () -> Void) -> UInt32 {
        let id = nextID
        nextID &+= 1
        if nextID == 0 { nextID = 1 }
        handlers[id] = handler
        return id
    }

    func unregisterHandler(id: UInt32) { handlers.removeValue(forKey: id) }
    func dispatch(id: UInt32) { handlers[id]?() }
}

private final class CarbonHotKeyStorage: @unchecked Sendable {
    struct SlotEntry {
        let hotKeyRef: EventHotKeyRef
        let dispatcherID: UInt32
    }

    var slots: [HotKeySlot: SlotEntry] = [:]
    var eventHandlerRef: EventHandlerRef?

    func unregisterSlot(_ slot: HotKeySlot) -> UInt32? {
        guard let entry = slots.removeValue(forKey: slot) else { return nil }
        UnregisterEventHotKey(entry.hotKeyRef)
        return entry.dispatcherID
    }

    func teardownAllCarbonHandles() -> [UInt32] {
        let removedIDs = slots.values.map(\.dispatcherID)
        for (_, entry) in slots {
            UnregisterEventHotKey(entry.hotKeyRef)
        }
        slots.removeAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        return removedIDs
    }

    deinit {
        let orphanedIDs = teardownAllCarbonHandles()
        if !orphanedIDs.isEmpty {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    for id in orphanedIDs { HotKeyDispatcher.shared.unregisterHandler(id: id) }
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
    guard let event else { return OSStatus(eventNotHandledErr) }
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
        MainActor.assumeIsolated { HotKeyDispatcher.shared.dispatch(id: triggeredID) }
    }
    return noErr
}

/// Registers system-wide Carbon hotkeys (overlay hide/show and previous/next sentence stepping)
/// from any active application without requiring Accessibility permissions.
@MainActor
public final class GlobalHotKeyManager {
    nonisolated fileprivate static let hotKeySignature: OSType = 0x4E50_4854 // 'NPHT'

    private let storage = CarbonHotKeyStorage()

    public private(set) var currentPreset: HideHotKeyPreset?
    public private(set) var isRegistered: Bool = false

    public private(set) var currentStepPreset: StepHotKeyPreset?
    public private(set) var stepHotKeysRegistered: Bool = false

    public init() {}

    @discardableResult
    public func register(
        preset: HideHotKeyPreset,
        onTrigger: @escaping @MainActor () -> Void
    ) -> HotKeyRegistrationResult {
        clearSlot(.hide)
        currentPreset = preset

        if let installError = ensureSharedHandlerInstalled(failurePrefix: "全域隱藏／顯示快捷鍵事件處理器安裝失敗") {
            isRegistered = false
            return installError
        }

        let status = registerSlot(.hide, keyCode: preset.keyCode, modifiers: preset.carbonModifiers, handler: onTrigger)
        guard status == noErr else {
            isRegistered = false
            return HotKeyRegistrationResult(
                isRegistered: false,
                statusMessage: "全域隱藏／顯示快捷鍵 \(preset.displayTitle) 註冊失敗（代碼 \(status)），可能與系統或其他軟體衝突，請嘗試切換其他組合鍵。"
            )
        }

        isRegistered = true
        return HotKeyRegistrationResult(
            isRegistered: true,
            statusMessage: "全域隱藏／顯示快捷鍵已啟用：\(preset.displayTitle)（無需輔助使用權限）"
        )
    }

    @discardableResult
    public func registerStepHotKeys(
        preset: StepHotKeyPreset,
        onPrevious: @escaping @MainActor () -> Void,
        onNext: @escaping @MainActor () -> Void
    ) -> HotKeyRegistrationResult {
        unregisterStepHotKeys()
        currentStepPreset = preset

        if let installError = ensureSharedHandlerInstalled(failurePrefix: "全域上／下一句快捷鍵事件處理器安裝失敗") {
            stepHotKeysRegistered = false
            return installError
        }

        let pairs: [(HotKeySlot, UInt32, @MainActor () -> Void)] = [
            (.stepPrevious, preset.previousKeyCode, onPrevious),
            (.stepNext, preset.nextKeyCode, onNext)
        ]
        for (slot, keyCode, handler) in pairs {
            let status = registerSlot(slot, keyCode: keyCode, modifiers: preset.carbonModifiers, handler: handler)
            guard status == noErr else {
                unregisterStepHotKeys()
                return HotKeyRegistrationResult(
                    isRegistered: false,
                    statusMessage: "全域上／下一句快捷鍵 \(preset.displayTitle) 註冊失敗（代碼 \(status)），可能與系統切換工作區衝突，請嘗試切換組合鍵。"
                )
            }
        }

        stepHotKeysRegistered = true
        return HotKeyRegistrationResult(
            isRegistered: true,
            statusMessage: "全域上／下一句快捷鍵已啟用：\(preset.displayTitle)（跨 App 不搶焦）"
        )
    }

    public func unregisterStepHotKeys() {
        clearSlot(.stepPrevious)
        clearSlot(.stepNext)
        stepHotKeysRegistered = false
    }

    public func unregisterAll() {
        let removedIDs = storage.teardownAllCarbonHandles()
        for id in removedIDs { HotKeyDispatcher.shared.unregisterHandler(id: id) }
        isRegistered = false
        stepHotKeysRegistered = false
    }

    public func unregister() { unregisterAll() }

    // MARK: - Private Carbon Slot Helpers

    private func ensureSharedHandlerInstalled(failurePrefix: String) -> HotKeyRegistrationResult? {
        guard storage.eventHandlerRef == nil else { return nil }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(GetApplicationEventTarget(), carbonHotKeyEventCallback, 1, &eventType, nil, &handlerRef)
        guard status == noErr, let handlerRef else {
            return HotKeyRegistrationResult(isRegistered: false, statusMessage: "\(failurePrefix)（代碼 \(status)），請改用懸浮欄或選單列操作。")
        }
        storage.eventHandlerRef = handlerRef
        return nil
    }

    private func registerSlot(
        _ slot: HotKeySlot,
        keyCode: UInt32,
        modifiers: UInt32,
        handler: @escaping @MainActor () -> Void
    ) -> OSStatus {
        clearSlot(slot)
        let dispatcherID = HotKeyDispatcher.shared.registerHandler(handler)
        let hotKeyID = EventHotKeyID(signature: Self.hotKeySignature, id: dispatcherID)
        var hotKeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), OptionBits(kEventHotKeyNoOptions), &hotKeyRef)
        guard status == noErr, let hotKeyRef else {
            HotKeyDispatcher.shared.unregisterHandler(id: dispatcherID)
            return status
        }
        storage.slots[slot] = .init(hotKeyRef: hotKeyRef, dispatcherID: dispatcherID)
        return noErr
    }

    private func clearSlot(_ slot: HotKeySlot) {
        if let removedID = storage.unregisterSlot(slot) {
            HotKeyDispatcher.shared.unregisterHandler(id: removedID)
        }
    }
}
