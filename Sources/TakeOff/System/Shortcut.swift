import Carbon.HIToolbox

/// Why a shortcut cannot be used.
enum ShortcutError: Error, Equatable {
    /// The key combination has none of Command, Control, or Option, so it would capture ordinary typing.
    case missingModifier
    /// macOS refused to register the combination; `status` is its result code.
    case unavailable(status: OSStatus)
}

/// One key plus modifiers, in the terms Carbon's hot key registration uses.
///
/// Every value holds Command, Control, or Option, also one decoded from storage, so a shortcut that would swallow
/// plain typing can never be registered.
struct Shortcut: Codable, Equatable {
    /// Carbon's modifier bits for the keys that make a combination safe to capture system-wide.
    static let requiredModifierBits = UInt32(cmdKey | controlKey | optionKey)

    /// The shortcut TakeOff uses until the user chooses another: Command-Shift-Space.
    static let standard = try! Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey | shiftKey))

    /// The virtual key code of the key, as in `kVK_Space`.
    let keyCode: UInt32
    /// Carbon modifier bits, as in `cmdKey | shiftKey`.
    let modifiers: UInt32

    private enum CodingKeys: String, CodingKey {
        case keyCode
        case modifiers
    }

    /// Creates a shortcut; throws `missingModifier` when none of Command, Control, or Option is held.
    init(keyCode: UInt32, modifiers: UInt32) throws {
        guard modifiers & Self.requiredModifierBits != 0 else { throw ShortcutError.missingModifier }
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Decodes and validates a stored shortcut, so an edited preferences file cannot bypass the modifier rule.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            keyCode: container.decode(UInt32.self, forKey: .keyCode), modifiers: container.decode(UInt32.self, forKey: .modifiers))
    }
}
