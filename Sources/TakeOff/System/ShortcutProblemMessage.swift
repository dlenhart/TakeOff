import Carbon.HIToolbox

/// The words shown when a shortcut cannot be used or read: what happened and what to do.
@MainActor
enum ShortcutProblemMessage {
    private static let whereSettingsAre = "Choose a shortcut in Settings: right-click the TakeOff icon in the menu bar."

    /// Why `error` stopped a shortcut from working, as a sentence fragment that fits after "because".
    static func reason(for error: any Error) -> String {
        switch error as? ShortcutError {
        case .missingModifier:
            return "a shortcut needs Command, Control, or Option"
        case .unavailable(let status) where status == eventHotKeyExistsErr:
            return "another app or macOS already uses it"
        case .unavailable(let status):
            return "macOS refused it (error \(status))"
        case nil:
            return "of an unexpected error (\(error))"
        }
    }

    /// The alert for a shortcut that could not be registered when TakeOff started.
    static func activationFailed(_ shortcut: Shortcut, error: any Error) -> String {
        "TakeOff could not set up its shortcut \(ShortcutText.text(for: shortcut)), because \(reason(for: error)). "
            + "The menu bar T still opens TakeOff. \(whereSettingsAre)"
    }

    /// The alert for a saved shortcut that cannot be decoded; the saved value is kept and the standard one is used.
    static func storedShortcutUnreadable(using shortcut: Shortcut) -> String {
        "TakeOff could not read the shortcut saved in its preferences, so it is using \(ShortcutText.text(for: shortcut)) for now. "
            + "The saved value was left as it was. \(whereSettingsAre)"
    }
}
