import Foundation

/// The words shown in the How to Use TakeOff window.
enum HelpText {
    /// A heading with the lines under it.
    struct Group: Equatable {
        /// The heading above the lines.
        let heading: String
        /// The lines, one paragraph each.
        let lines: [String]
    }

    /// A line split into its leading label, such as "Open:", and the rest; the label is nil when the line has none.
    ///
    /// The window shows labels in bold so the eye finds each instruction quickly. Only a colon within the first
    /// few words counts, so sentences that merely contain a colon later are not split.
    static func labelAndText(of line: String) -> (label: String?, text: String) {
        let longestLabelLength = 20
        guard let colonRange = line.range(of: ": "),
              line.distance(from: line.startIndex, to: colonRange.lowerBound) < longestLabelLength
        else { return (nil, line) }
        return (String(line[..<colonRange.upperBound]), String(line[colonRange.upperBound...]))
    }

    /// The title bar text of the window.
    static let windowTitle = "How to Use TakeOff"

    /// How to open the launcher, naming the shortcut as it is now (symbols, then words).
    static func openLine(shortcutText: String, spelledOutShortcutText: String) -> String {
        "Open: press \(shortcutText) (\(spelledOutShortcutText)), or click the TakeOff icon in the menu bar."
    }

    /// The three groups, with the live shortcut worked into the first line.
    static func groups(shortcutText: String, spelledOutShortcutText: String) -> [Group] {
        [
            Group(heading: "How to use TakeOff", lines: [
                openLine(shortcutText: shortcutText, spelledOutShortcutText: spelledOutShortcutText),
                "Find an app: start typing. Names that start with what you type come first.",
                "Move: Tab or → for the next app, Shift+Tab or ← for the previous one. You can also scroll or swipe.",
                "Open apps: press Return, or click an app's icon.",
                "Close: Esc clears your typing; Esc again closes TakeOff. Clicking anywhere else closes it too.",
                "In the middle: your most-used apps, or your own top apps if you turned that on in Settings.",
            ]),
            Group(heading: "More options", lines: [
                "Right-click (or Control-click) the TakeOff icon in the menu bar for Settings, About, Rescan Applications and Quit.",
                "If the menu bar icon shows a warning sign, that menu explains what is wrong.",
                "Settings (the gear in the launcher, or the menu) changes the shortcut, starts TakeOff at login, and chooses your top apps.",
            ]),
            Group(heading: "Good to know", lines: [
                "TakeOff lists the apps in Applications, in the Applications folder in your home folder, and the system apps. "
                    + "New apps appear on their own; if one does not, choose Rescan Applications.",
                "TakeOff needs no special permissions. What you open is remembered only on this Mac.",
            ]),
        ]
    }
}
