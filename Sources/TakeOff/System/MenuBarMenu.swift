import AppKit

/// Builds the menu bar item's secondary menu: current problems, How to Use, About, Settings, Rescan, Quit.
@MainActor
enum MenuBarMenu {
    /// The commands the menu sends to its target.
    struct Commands {
        /// Receives every command.
        let target: AnyObject
        /// Opens the How to Use TakeOff window.
        let openHelp: Selector
        /// Opens the About window.
        let openAbout: Selector
        /// Opens the settings window.
        let openSettings: Selector
        /// Scans the application folders again.
        let rescan: Selector
        /// Quits TakeOff.
        let quit: Selector
    }

    /// Menu items do not wrap, so long messages are broken into lines of about this many characters.
    static let maximumLineLength = 60

    /// A menu listing `problemMessages` (if any) above the commands.
    static func make(problemMessages: [String], commands: Commands) -> NSMenu {
        let menu = NSMenu()
        if !problemMessages.isEmpty {
            menu.addItem(.sectionHeader(title: "Problems"))
            problemMessages.forEach { menu.addItem(problemItem($0)) }
            menu.addItem(.separator())
        }
        menu.addItem(commandItem("How to Use TakeOff", action: commands.openHelp, target: commands.target))
        menu.addItem(commandItem("About TakeOff", action: commands.openAbout, target: commands.target))
        menu.addItem(.separator())
        menu.addItem(commandItem("Settings…", action: commands.openSettings, target: commands.target))
        menu.addItem(commandItem("Rescan Applications", action: commands.rescan, target: commands.target))
        menu.addItem(.separator())
        menu.addItem(commandItem("Quit TakeOff", action: commands.quit, target: commands.target))
        return menu
    }

    /// `message` with line breaks between words so no line is longer than `maximumLineLength`, unless one word is.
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

    /// Without an action the item is shown disabled: it informs and does nothing when chosen.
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
