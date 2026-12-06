import AppKit

/// Builds the menu bar menu: problems, then the commands.
@MainActor
enum MenuBarMenu {
    /// The menu's actions.
    struct Commands {
        /// Target for every action.
        let target: AnyObject
        /// How to Use TakeOff.
        let openHelp: Selector
        /// About TakeOff.
        let openAbout: Selector
        /// Settings.
        let openSettings: Selector
        /// Rescan Applications.
        let rescan: Selector
        /// Quit.
        let quit: Selector
    }

    /// Menu items don't wrap, so long messages are broken at about this many characters.
    static let maximumLineLength = 60

    /// The menu, with any problems on top.
    static func make(problemMessages: [String], commands: Commands) -> NSMenu {
        let menu = NSMenu()
        if !problemMessages.isEmpty {
            menu.addItem(.sectionHeader(title: UserText.MenuBar.problemsHeader))
            problemMessages.forEach { menu.addItem(problemItem($0)) }
            menu.addItem(.separator())
        }
        menu.addItem(commandItem(UserText.MenuBar.help, action: commands.openHelp, target: commands.target))
        menu.addItem(commandItem(UserText.MenuBar.about, action: commands.openAbout, target: commands.target))
        menu.addItem(.separator())
        menu.addItem(commandItem(UserText.MenuBar.settings, action: commands.openSettings, target: commands.target))
        menu.addItem(commandItem(UserText.MenuBar.rescan, action: commands.rescan, target: commands.target))
        menu.addItem(.separator())
        menu.addItem(commandItem(UserText.MenuBar.quit, action: commands.quit, target: commands.target))
        return menu
    }

    /// Breaks `message` between words so lines stay within `maximumLineLength`.
    static func wrapped(_ message: String, maximumLineLength: Int) -> String {
        var lines: [String] = []
        var currentLine = ""
        for word in message.split(separator: " ", omittingEmptySubsequences: true) {
            if currentLine.isEmpty {
                currentLine = String(word)
                continue
            }
            if currentLine.count + 1 + word.count > maximumLineLength {
                lines.append(currentLine)
                currentLine = String(word)
                continue
            }
            currentLine += " " + word
        }
        if !currentLine.isEmpty { lines.append(currentLine) }
        return lines.joined(separator: "\n")
    }

    // No action, so it shows as disabled text.
    private static func problemItem(_ message: String) -> NSMenuItem {
        let item = NSMenuItem()
        item.attributedTitle = NSAttributedString(string: wrapped(message, maximumLineLength: maximumLineLength))
        item.toolTip = message
        return item
    }

    private static func commandItem(_ title: String, action: Selector, target: AnyObject) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = target
        return item
    }
}
