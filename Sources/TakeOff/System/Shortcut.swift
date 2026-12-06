import Carbon.HIToolbox

/// Why a shortcut can't be used.
enum ShortcutError: Error, Equatable {
    /// No Command, Control or Option, so it would swallow normal typing.
    case missingModifier
    /// macOS refused it.
    case unavailable(status: OSStatus)
}

/// A key plus Carbon modifiers. Always includes Command, Control or Option, even when decoded from storage.
struct Shortcut: Codable, Equatable {
    /// At least one of these is required.
    static let requiredModifierBits = UInt32(cmdKey | controlKey | optionKey)

    /// Shift-Command-Space.
    static let standard = try! Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey | shiftKey))

    /// e.g. `kVK_Space`.
    let keyCode: UInt32
    /// e.g. `cmdKey | shiftKey`.
    let modifiers: UInt32

    private enum CodingKeys: String, CodingKey {
        case keyCode
        case modifiers
    }

    /// Throws `missingModifier` without Command, Control or Option.
    init(keyCode: UInt32, modifiers: UInt32) throws {
        guard modifiers & Self.requiredModifierBits != 0 else { throw ShortcutError.missingModifier }
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Validates on decode so an edited preferences file can't skip the rule.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            keyCode: container.decode(UInt32.self, forKey: .keyCode), modifiers: container.decode(UInt32.self, forKey: .modifiers))
    }
}
