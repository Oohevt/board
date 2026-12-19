import AppKit
import Carbon

struct HotKeyShortcut: Codable, Equatable, Sendable {
    let keyCode: UInt32
    let modifiers: UInt32

    static let allowedCarbonModifiers: UInt32 =
        UInt32(cmdKey) | UInt32(optionKey) | UInt32(controlKey) | UInt32(shiftKey)

    static let primaryCarbonModifiers: UInt32 =
        UInt32(cmdKey) | UInt32(optionKey) | UInt32(controlKey)

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers & Self.allowedCarbonModifiers
    }

    var hasPrimaryModifier: Bool {
        (modifiers & Self.primaryCarbonModifiers) != 0
    }

    var isFunctionKey: Bool {
        Self.functionKeyCodes.contains(keyCode)
    }

    var isValid: Bool {
        !Self.modifierOnlyKeyCodes.contains(keyCode) && (hasPrimaryModifier || isFunctionKey)
    }

    var displayString: String {
        Self.modifierSymbols(for: modifiers) + Self.keyLabel(for: keyCode)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    static func modifierSymbols(for carbonModifiers: UInt32) -> String {
        var symbols = ""
        if (carbonModifiers & UInt32(controlKey)) != 0 { symbols += "⌃" }
        if (carbonModifiers & UInt32(optionKey)) != 0 { symbols += "⌥" }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { symbols += "⇧" }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { symbols += "⌘" }
        return symbols
    }

    static func isModifierOnlyKeyCode(_ keyCode: UInt32) -> Bool {
        modifierOnlyKeyCodes.contains(keyCode)
    }

    private static let modifierOnlyKeyCodes: Set<UInt32> = [
        UInt32(kVK_Command),
        UInt32(kVK_RightCommand),
        UInt32(kVK_Shift),
        UInt32(kVK_RightShift),
        UInt32(kVK_Option),
        UInt32(kVK_RightOption),
        UInt32(kVK_Control),
        UInt32(kVK_RightControl),
        UInt32(kVK_CapsLock),
        UInt32(kVK_Function)
    ]

    private static let functionKeyCodes: Set<UInt32> = [
        UInt32(kVK_F1), UInt32(kVK_F2), UInt32(kVK_F3), UInt32(kVK_F4),
        UInt32(kVK_F5), UInt32(kVK_F6), UInt32(kVK_F7), UInt32(kVK_F8),
        UInt32(kVK_F9), UInt32(kVK_F10), UInt32(kVK_F11), UInt32(kVK_F12),
        UInt32(kVK_F13), UInt32(kVK_F14), UInt32(kVK_F15), UInt32(kVK_F16),
        UInt32(kVK_F17), UInt32(kVK_F18), UInt32(kVK_F19), UInt32(kVK_F20)
    ]

    private static let keyLabels: [UInt32: String] = [
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
        UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
        UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
        UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
        UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
        UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
        UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",

        UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
        UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
        UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
        UInt32(kVK_ANSI_9): "9",

        UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=",
        UInt32(kVK_ANSI_LeftBracket): "[", UInt32(kVK_ANSI_RightBracket): "]",
        UInt32(kVK_ANSI_Backslash): "\\", UInt32(kVK_ANSI_Semicolon): ";",
        UInt32(kVK_ANSI_Quote): "'", UInt32(kVK_ANSI_Comma): ",",
        UInt32(kVK_ANSI_Period): ".", UInt32(kVK_ANSI_Slash): "/",
        UInt32(kVK_ANSI_Grave): "`",

        UInt32(kVK_Space): "Space",
        UInt32(kVK_Return): "↩",
        UInt32(kVK_Tab): "⇥",
        UInt32(kVK_Delete): "⌫",
        UInt32(kVK_ForwardDelete): "⌦",
        UInt32(kVK_Escape): "⎋",
        UInt32(kVK_LeftArrow): "←",
        UInt32(kVK_RightArrow): "→",
        UInt32(kVK_UpArrow): "↑",
        UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_Home): "↖",
        UInt32(kVK_End): "↘",
        UInt32(kVK_PageUp): "⇞",
        UInt32(kVK_PageDown): "⇟",

        UInt32(kVK_ANSI_Keypad0): "Num0", UInt32(kVK_ANSI_Keypad1): "Num1",
        UInt32(kVK_ANSI_Keypad2): "Num2", UInt32(kVK_ANSI_Keypad3): "Num3",
        UInt32(kVK_ANSI_Keypad4): "Num4", UInt32(kVK_ANSI_Keypad5): "Num5",
        UInt32(kVK_ANSI_Keypad6): "Num6", UInt32(kVK_ANSI_Keypad7): "Num7",
        UInt32(kVK_ANSI_Keypad8): "Num8", UInt32(kVK_ANSI_Keypad9): "Num9",
        UInt32(kVK_ANSI_KeypadEnter): "⌤",
        UInt32(kVK_ANSI_KeypadPlus): "Num+",
        UInt32(kVK_ANSI_KeypadMinus): "Num-",
        UInt32(kVK_ANSI_KeypadMultiply): "Num*",
        UInt32(kVK_ANSI_KeypadDivide): "Num/",
        UInt32(kVK_ANSI_KeypadDecimal): "Num.",
        UInt32(kVK_ANSI_KeypadEquals): "Num=",

        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3",
        UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
        UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9",
        UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12",
        UInt32(kVK_F13): "F13", UInt32(kVK_F14): "F14", UInt32(kVK_F15): "F15",
        UInt32(kVK_F16): "F16", UInt32(kVK_F17): "F17", UInt32(kVK_F18): "F18",
        UInt32(kVK_F19): "F19", UInt32(kVK_F20): "F20"
    ]

    static func keyLabel(for keyCode: UInt32) -> String {
        keyLabels[keyCode] ?? "Key\(keyCode)"
    }
}

@MainActor
final class GlobalHotKeyManager {
    // 'BRDQ' (Board Quota)
    private nonisolated static let signature: OSType = 0x42524451
    private nonisolated static let hotKeyID: UInt32 = 1

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?
    private var currentShortcut: HotKeyShortcut?
    private var isPaused: Bool = false

    var onTrigger: (() -> Void)?

    init() {
        installEventHandler()
    }

    func update(shortcut: HotKeyShortcut?, recording: Bool) -> String? {
        if recording {
            isPaused = true
            unregister()
            return nil
        }
        if !isPaused && currentShortcut == shortcut && hotKeyRef != nil { return nil }
        isPaused = false
        if let error = applyRegistration(shortcut) {
            if let previous = currentShortcut, previous != shortcut, applyRegistration(previous) == nil {
                return error + "，已恢复原快捷键"
            }
            return error
        }
        currentShortcut = shortcut
        return nil
    }

    var registeredShortcut: HotKeyShortcut? { hotKeyRef == nil ? nil : currentShortcut }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    func teardown() {
        unregister()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    private func applyRegistration(_ shortcut: HotKeyShortcut?) -> String? {
        unregister()
        guard let shortcut else { return nil }
        guard shortcut.isValid else {
            return "快捷键无效，请重新录制"
        }

        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: Self.hotKeyID)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            id,
            GetApplicationEventTarget(),
            0,
            &ref
        )

        if status == noErr, let ref {
            hotKeyRef = ref
            return nil
        }
        return "快捷键注册失败，可能与系统或其他应用冲突"
    }

    private func installEventHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return noErr }
            var pressedID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &pressedID
            )
            guard status == noErr,
                  pressedID.signature == GlobalHotKeyManager.signature,
                  pressedID.id == GlobalHotKeyManager.hotKeyID
            else {
                return noErr
            }
            let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in
                manager.onTrigger?()
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
    }
}
