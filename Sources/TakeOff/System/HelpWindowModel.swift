import Observation

/// What the help window shows that is not fixed text: the shortcut in use.
@MainActor
@Observable
final class HelpWindowModel {
    @ObservationIgnored private let settings: Settings

    /// The shortcut in use, as in "⇧⌘Space".
    private(set) var shortcutText = ""
    /// The shortcut in use in words, as in "Shift + Cmd + Space".
    private(set) var spelledOutShortcutText = ""

    /// Creates a model over `settings`, showing its current shortcut.
    init(settings: Settings) {
        self.settings = settings
        refresh()
    }

    /// Reads the shortcut again; called each time the window opens, since it may have been changed meanwhile.
    func refresh() {
        shortcutText = ShortcutText.text(for: settings.shortcut)
        spelledOutShortcutText = ShortcutText.spelledOutText(for: settings.shortcut)
    }

    /// The groups of help text with the current shortcut in them.
    var groups: [HelpText.Group] {
        HelpText.groups(shortcutText: shortcutText, spelledOutShortcutText: spelledOutShortcutText)
    }
}
