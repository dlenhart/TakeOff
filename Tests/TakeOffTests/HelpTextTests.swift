import Testing
@testable import TakeOff

@MainActor
struct HelpTextTests {
    @Test func openLineShowsTheCurrentShortcut() throws {
        let fixture = SettingsFixture()
        try fixture.store(makeCommandOptionK())
        let model = HelpWindowModel(settings: fixture.settings)
        #expect(model.shortcutText == "⌥⌘K")
        #expect(model.spelledOutShortcutText == "Option + Cmd + K")
        let firstLine = try #require(model.groups.first?.lines.first)
        #expect(firstLine == "Open: press ⌥⌘K (Option + Cmd + K), or click the TakeOff icon in the menu bar.")
    }

    @Test func modelFollowsAChangedShortcutOnRefresh() throws {
        let fixture = SettingsFixture()
        let model = HelpWindowModel(settings: fixture.settings)
        try fixture.settings.changeShortcut(to: makeControlF5())
        model.refresh()
        #expect(model.shortcutText == "⌃F5")
    }

    @Test func thereAreThreeHeadedGroups() {
        let groups = UserText.Help.groups(shortcutText: "X", spelledOutShortcutText: "Y")
        #expect(groups.map(\.heading) == ["How to use TakeOff", "More options", "Good to know"])
        #expect(groups.map(\.lines.count) == [6, 3, 2])
    }

    @Test func theCopyIsVerbatim() {
        let groups = UserText.Help.groups(shortcutText: "⇧⌘Space", spelledOutShortcutText: "Shift + Cmd + Space")
        #expect(groups == [
            UserText.Help.Group(heading: "How to use TakeOff", lines: [
                "Open: press ⇧⌘Space (Shift + Cmd + Space), or click the TakeOff icon in the menu bar.",
                "Find an app: start typing. Names that start with what you type come first.",
                "Move: Tab or → for the next app, Shift+Tab or ← for the previous one. You can also scroll or swipe.",
                "Open apps: press Return, or click an app's icon.",
                "Close: Esc clears your typing; Esc again closes TakeOff. Clicking anywhere else closes it too.",
                "In the middle: your most-used apps, or your own top apps if you turned that on in Settings.",
            ]),
            UserText.Help.Group(heading: "More options", lines: [
                "Right-click (or Control-click) the TakeOff icon in the menu bar for Settings, About, Rescan Applications and Quit.",
                "If the menu bar icon shows a warning sign, that menu explains what is wrong.",
                "Settings (the gear in the launcher, or the menu) changes the shortcut, starts TakeOff at login, and chooses your top apps.",
            ]),
            UserText.Help.Group(heading: "Good to know", lines: [
                "TakeOff lists the apps in Applications, in the Applications folder in your home folder, and the system apps, leaving out uninstallers and background helpers. New apps appear on their own; if one does not, choose Rescan Applications.",
                "TakeOff needs no special permissions. What you open is remembered only on this Mac.",
            ]),
        ])
    }

    @Test func aLeadingLabelIsSplitOffForBold() {
        let parts = UserText.Help.labelAndText(of: "Find an app: start typing.")
        #expect(parts.label == "Find an app: ")
        #expect(parts.text == "start typing.")
    }

    @Test func linesWithoutAShortLeadingLabelStayWhole() {
        let line = "Right-click (or Control-click) the TakeOff icon in the menu bar for Settings: see below."
        #expect(UserText.Help.labelAndText(of: line).label == nil)
        #expect(UserText.Help.labelAndText(of: line).text == line)
    }

    @Test func everyLineOfTheFirstGroupHasALabel() {
        let firstGroup = UserText.Help.groups(shortcutText: "⇧⌘Space", spelledOutShortcutText: "Shift + Cmd + Space")[0]
        let labels = firstGroup.lines.map { UserText.Help.labelAndText(of: $0).label }
        #expect(labels == ["Open: ", "Find an app: ", "Move: ", "Open apps: ", "Close: ", "In the middle: "])
    }
}
