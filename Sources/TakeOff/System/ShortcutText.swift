import Carbon.HIToolbox
import Foundation

/// Writes shortcuts the way macOS menus do, as in "⇧⌘Space".
@MainActor
enum ShortcutText {
    /// Names for keys whose character is invisible or ambiguous; other keys are named by the keyboard layout.
    private static let specialKeyNames: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Tab: "⇥", kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑",
        kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_Help: "Help",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    /// Words for the keys that `specialKeyNames` writes as a symbol.
    private static let spelledOutKeyNames: [Int: String] = [
        kVK_Return: "Return", kVK_ANSI_KeypadEnter: "Enter", kVK_Tab: "Tab", kVK_Delete: "Delete",
        kVK_ForwardDelete: "Forward Delete", kVK_Escape: "Esc", kVK_LeftArrow: "Left Arrow", kVK_RightArrow: "Right Arrow",
        kVK_UpArrow: "Up Arrow", kVK_DownArrow: "Down Arrow", kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "Page Up",
        kVK_PageDown: "Page Down",
    ]

    /// Each modifier's Carbon bit with its symbol and word, in the order macOS menus show them.
    private static let modifiers: [(bit: Int, symbol: String, word: String)] = [
        (controlKey, "⌃", "Ctrl"), (optionKey, "⌥", "Option"), (shiftKey, "⇧", "Shift"), (cmdKey, "⌘", "Cmd"),
    ]

    /// The modifier symbols followed by the key's name.
    static func text(for shortcut: Shortcut) -> String {
        let symbols = pressedModifiers(in: shortcut).map(\.symbol).joined()
        return symbols + keyName(for: shortcut.keyCode, isSpelledOut: false)
    }

    /// The modifier and key words joined with " + ", as in "Shift + Cmd + Space".
    static func spelledOutText(for shortcut: Shortcut) -> String {
        let words = pressedModifiers(in: shortcut).map(\.word)
        return (words + [keyName(for: shortcut.keyCode, isSpelledOut: true)]).joined(separator: " + ")
    }

    private static func pressedModifiers(in shortcut: Shortcut) -> [(bit: Int, symbol: String, word: String)] {
        modifiers.filter { shortcut.modifiers & UInt32($0.bit) != 0 }
    }

    private static func keyName(for keyCode: UInt32, isSpelledOut: Bool) -> String {
        if isSpelledOut, let word = spelledOutKeyNames[Int(keyCode)] { return word }
        if let name = specialKeyNames[Int(keyCode)] { return name }
        return characterFromKeyboardLayout(for: keyCode)?.uppercased() ?? "Key \(keyCode)"
    }

    /// The character the current keyboard layout types for `keyCode` with no modifiers, so "Z" on a German layout is right.
    private static func characterFromKeyboardLayout(for keyCode: UInt32) -> String? {
        guard
            let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
            let layoutPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layoutData = Unmanaged<CFData>.fromOpaque(layoutPointer).takeUnretainedValue() as Data
        var deadKeyState: UInt32 = 0
        var characters = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = layoutData.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeyState, characters.count, &length,
                &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
