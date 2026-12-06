import Observation

/// The help window's live part: the current shortcut.
@MainActor
@Observable
final class HelpWindowModel {
    @ObservationIgnored private let settings: Settings

    /// e.g. "⇧⌘Space".
    private(set) var shortcutText = ""
    /// e.g. "Shift + Cmd + Space".
    private(set) var spelledOutShortcutText = ""

    /// Creates the model.
    init(settings: Settings) {
        self.settings = settings
        refresh()
    }

    /// Re-reads the shortcut; called each time the window opens.
    func refresh() {
        shortcutText = ShortcutText.text(for: settings.shortcut)
        spelledOutShortcutText = ShortcutText.spelledOutText(for: settings.shortcut)
    }

    /// The help text with the current shortcut.
    var groups: [UserText.Help.Group] {
        UserText.Help.groups(shortcutText: shortcutText, spelledOutShortcutText: spelledOutShortcutText)
    }
}
