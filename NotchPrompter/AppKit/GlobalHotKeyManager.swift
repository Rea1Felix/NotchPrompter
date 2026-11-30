import Carbon.HIToolbox
import Foundation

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

public enum VoiceFollowHotKeyPreset: String, CaseIterable, Identifiable, Sendable {
    case controlShiftSpace
    case controlShiftP
    case controlOptionP

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .controlShiftSpace: return "⌃⇧␣"
        case .controlShiftP: return "⌃⇧P"
        case .controlOptionP: return "⌃⌥P"
        }
    }

    public var keyCode: UInt32 {
        self == .controlShiftSpace ? UInt32(kVK_Space) : UInt32(kVK_ANSI_P)
    }

    public var carbonModifiers: UInt32 {
        self == .controlOptionP ? UInt32(controlKey | optionKey) : UInt32(controlKey | shiftKey)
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
    case hide, stepPrevious, stepNext, voiceFollow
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

@MainActor
public final class GlobalHotKeyManager {
    private struct SlotEntry {
        let hotKeyRef: EventHotKeyRef
        let dispatcherID: UInt32
    }

    nonisolated private static func fourCharCode(_ ascii: String) -> OSType {
        ascii.utf8.reduce(0) { ($0 << 8) | OSType($1) }
    }

    nonisolated fileprivate static let hotKeySignature: OSType = fourCharCode("NPHT")

    private var slots: [HotKeySlot: SlotEntry] = [:]
    private var eventHandlerRef: EventHandlerRef?

    public private(set) var currentPreset: HideHotKeyPreset?
    public private(set) var isRegistered: Bool = false

    public private(set) var currentStepPreset: StepHotKeyPreset?
    public private(set) var stepHotKeysRegistered: Bool = false

    public private(set) var currentVoiceFollowPreset: VoiceFollowHotKeyPreset?
    public private(set) var voiceFollowHotKeyRegistered: Bool = false

    public init() {}

    isolated deinit {
        unregisterAll()
    }

    @discardableResult
    public func register(
        preset: HideHotKeyPreset,
        onTrigger: @escaping @MainActor () -> Void
    ) -> HotKeyRegistrationResult {
        currentPreset = preset
        let result = registerSingleSlot(
            .hide,
            keyCode: preset.keyCode,
            modifiers: preset.carbonModifiers,
            label: "全域隱藏／顯示快捷鍵",
            displayTitle: preset.displayTitle,
            successSuffix: "無需輔助使用權限",
            onTrigger: onTrigger
        )
        isRegistered = result.isRegistered
        return result
    }

    @discardableResult
    public func registerVoiceFollowHotKey(
        preset: VoiceFollowHotKeyPreset,
        onTrigger: @escaping @MainActor () -> Void
    ) -> HotKeyRegistrationResult {
        currentVoiceFollowPreset = preset
        let result = registerSingleSlot(
            .voiceFollow,
            keyCode: preset.keyCode,
            modifiers: preset.carbonModifiers,
            label: "全域繼續／暫停跟讀快捷鍵",
            displayTitle: preset.displayTitle,
            successSuffix: "跨 App 不搶焦",
            onTrigger: onTrigger
        )
        voiceFollowHotKeyRegistered = result.isRegistered
        return result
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

    public func unregisterVoiceFollowHotKey() {
        clearSlot(.voiceFollow)
        voiceFollowHotKeyRegistered = false
    }

    public func unregisterAll() {
        for (_, entry) in slots {
            UnregisterEventHotKey(entry.hotKeyRef)
            HotKeyDispatcher.shared.unregisterHandler(id: entry.dispatcherID)
        }
        slots.removeAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        isRegistered = false
        stepHotKeysRegistered = false
        voiceFollowHotKeyRegistered = false
    }

    private func registerSingleSlot(
        _ slot: HotKeySlot,
        keyCode: UInt32,
        modifiers: UInt32,
        label: String,
        displayTitle: String,
        successSuffix: String,
        onTrigger: @escaping @MainActor () -> Void
    ) -> HotKeyRegistrationResult {
        clearSlot(slot)
        if let installError = ensureSharedHandlerInstalled(failurePrefix: "\(label)事件處理器安裝失敗") {
            return installError
        }
        let status = registerSlot(slot, keyCode: keyCode, modifiers: modifiers, handler: onTrigger)
        guard status == noErr else {
            return HotKeyRegistrationResult(
                isRegistered: false,
                statusMessage: "\(label) \(displayTitle) 註冊失敗（代碼 \(status)），可能與系統或其他軟體衝突，請嘗試切換其他組合鍵。"
            )
        }
        return HotKeyRegistrationResult(
            isRegistered: true,
            statusMessage: "\(label)已啟用：\(displayTitle)（\(successSuffix)）"
        )
    }

    private func ensureSharedHandlerInstalled(failurePrefix: String) -> HotKeyRegistrationResult? {
        guard eventHandlerRef == nil else { return nil }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(GetApplicationEventTarget(), carbonHotKeyEventCallback, 1, &eventType, nil, &handlerRef)
        guard status == noErr, let handlerRef else {
            return HotKeyRegistrationResult(isRegistered: false, statusMessage: "\(failurePrefix)（代碼 \(status)），請改用懸浮欄或選單列操作。")
        }
        eventHandlerRef = handlerRef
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
        slots[slot] = SlotEntry(hotKeyRef: hotKeyRef, dispatcherID: dispatcherID)
        return noErr
    }

    private func clearSlot(_ slot: HotKeySlot) {
        guard let entry = slots.removeValue(forKey: slot) else { return }
        UnregisterEventHotKey(entry.hotKeyRef)
        HotKeyDispatcher.shared.unregisterHandler(id: entry.dispatcherID)
    }
}
