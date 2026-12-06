import Carbon.HIToolbox
import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

@MainActor
struct SettingsTests {
    @Test func withNothingStoredTheStandardShortcutIsRegisteredAndNothingIsStored() {
        let fixture = SettingsFixture()
        fixture.settings.activateShortcut()
        #expect(fixture.settings.shortcut == .standard)
        #expect(fixture.registrar.registered == [.standard])
        #expect(fixture.settings.isShortcutRegistered)
        #expect(fixture.storedValue == nil)
        #expect(fixture.alerts.isEmpty)
    }

    @Test func aStoredShortcutIsTheOneRegistered() throws {
        let fixture = SettingsFixture()
        try fixture.store(makeCommandOptionK())
        fixture.settings.activateShortcut()
        #expect(fixture.registrar.registered == [try makeCommandOptionK()])
    }

    @Test func failedReplacementKeepsTheOldShortcut() throws {
        let fixture = SettingsFixture()
        try fixture.store(makeCommandOptionK())
        let storedBefore = try #require(fixture.storedValue as? Data)
        fixture.settings.activateShortcut()
        fixture.registrar.refusedShortcuts = [try makeControlF5()]
        #expect(throws: ShortcutError.unavailable(status: OSStatus(eventHotKeyExistsErr))) {
            try fixture.settings.changeShortcut(to: makeControlF5())
        }
        #expect(fixture.registrar.registered == [try makeCommandOptionK()])
        #expect(fixture.settings.shortcut == (try makeCommandOptionK()))
        #expect(fixture.storedValue as? Data == storedBefore)
    }

    @Test func aChangeIsRegisteredThenStoredAndResolvesTheShortcutProblem() throws {
        let fixture = SettingsFixture()
        fixture.registrar.refusedShortcuts = [.standard]
        fixture.settings.activateShortcut()
        #expect(fixture.problems.messages[.shortcut] != nil)
        try fixture.settings.changeShortcut(to: makeControlF5())
        #expect(fixture.registrar.registered == [try makeControlF5()])
        #expect(fixture.settings.shortcut == (try makeControlF5()))
        let stored = try JSONDecoder().decode(Shortcut.self, from: try #require(fixture.storedValue as? Data))
        #expect(stored == (try makeControlF5()))
        #expect(fixture.problems.messages[.shortcut] == nil)
    }

    @Test func undecodableStoredShortcutAlertsAndIsNotOverwritten() throws {
        let fixture = SettingsFixture()
        let unreadable = Data("not a shortcut".utf8)
        fixture.defaults.set(unreadable, forKey: Settings.shortcutDefaultsKey)
        fixture.settings.activateShortcut()
        #expect(fixture.alerts.count == 1)
        let alert = try #require(fixture.alerts.first)
        #expect(alert.contains("could not read the shortcut") && alert.contains("⇧⌘Space") && alert.contains("Settings"))
        #expect(fixture.problems.messages[.shortcut] == alert)
        #expect(fixture.settings.shortcut == .standard)
        #expect(fixture.registrar.registered == [.standard])
        #expect(fixture.storedValue as? Data == unreadable)
    }

    /// A stored value of the wrong type is not "nothing stored": it is reported and kept as well.
    @Test func aStoredValueThatIsNotDataAlertsAndIsKept() {
        let fixture = SettingsFixture()
        fixture.defaults.set("⌘K", forKey: Settings.shortcutDefaultsKey)
        _ = fixture.settings
        #expect(fixture.alerts.count == 1)
        #expect(fixture.storedValue as? String == "⌘K")
    }

    @Test func aStartupRefusalAlertsWithTheReasonAndWhatToDo() throws {
        let fixture = SettingsFixture()
        fixture.registrar.refusedShortcuts = [.standard]
        fixture.settings.activateShortcut()
        #expect(fixture.alerts.count == 1)
        let alert = try #require(fixture.alerts.first)
        #expect(alert.contains("⇧⌘Space") && alert.contains("another app or macOS already uses it") && alert.contains("Settings"))
        #expect(!fixture.settings.isShortcutRegistered)
    }

    @Test func launchAtLoginIsOffByDefaultAndFollowsTheLoginItem() throws {
        let fixture = SettingsFixture()
        #expect(!fixture.settings.isLaunchingAtLogin)
        try fixture.settings.setLaunchingAtLogin(true)
        #expect(fixture.settings.isLaunchingAtLogin)
        try fixture.settings.setLaunchingAtLogin(false)
        #expect(!fixture.settings.isLaunchingAtLogin)
    }

    @Test func aRefusedLoginItemIsThrown() {
        let fixture = SettingsFixture()
        fixture.loginItem.registerError = TestFailure(message: "no bundle")
        #expect(throws: TestFailure.self) { try fixture.settings.setLaunchingAtLogin(true) }
        #expect(!fixture.settings.isLaunchingAtLogin)
    }

    // MARK: Chosen top apps

    @Test func chosenTopAppsAreOffAndEmptyByDefault() {
        let fixture = SettingsFixture()
        #expect(!fixture.settings.isUsingChosenTopApps)
        #expect(fixture.settings.chosenTopApps.isEmpty)
        #expect(fixture.problems.messages[.topApps] == nil)
    }

    @Test func chosenTopAppsSurviveARestart() {
        let fixture = SettingsFixture()
        let picks = makeLauncherApplications(2).map(\.identity)
        fixture.settings.setUsingChosenTopApps(true)
        fixture.settings.setChosenTopApps(picks.reversed())
        let restarted = Settings(
            defaults: fixture.defaults, globalShortcut: fixture.globalShortcut, problems: fixture.problems, loginItem: fixture.loginItem)
        #expect(restarted.isUsingChosenTopApps)
        #expect(restarted.chosenTopApps == picks.reversed())
    }

    @Test func changingTopAppsTellsTheListener() {
        let fixture = SettingsFixture()
        var changeCount = 0
        fixture.settings.onTopAppsChange = { changeCount += 1 }
        fixture.settings.setUsingChosenTopApps(true)
        #expect(changeCount == 1)
        fixture.settings.setChosenTopApps(makeLauncherApplications(1).map(\.identity))
        #expect(changeCount == 2)
    }

    @Test func prioritizedIdentitiesAreEmptyWhileTheToggleIsOff() {
        let fixture = SettingsFixture()
        let applications = makeLauncherApplications(3)
        fixture.settings.setChosenTopApps([applications[2].identity, applications[0].identity])
        #expect(fixture.settings.prioritizedIdentities(in: applications).isEmpty)
        fixture.settings.setUsingChosenTopApps(true)
        #expect(fixture.settings.prioritizedIdentities(in: applications) == [applications[2].identity, applications[0].identity])
    }

    @Test func prioritizedIdentitiesKeepTheStoredOrder() {
        let fixture = SettingsFixture()
        let applications = makeLauncherApplications(3)
        fixture.settings.setUsingChosenTopApps(true)
        fixture.settings.setChosenTopApps([applications[2].identity, applications[0].identity, applications[1].identity])
        #expect(fixture.settings.prioritizedIdentities(in: applications) == [applications[2].identity, applications[0].identity, applications[1].identity])
    }

    @Test func unreadableStoredPicksAreReportedAndIgnored() {
        let fixture = SettingsFixture()
        fixture.defaults.set("garbage", forKey: Settings.chosenTopAppsDefaultsKey)
        #expect(fixture.settings.chosenTopApps.isEmpty)
        #expect(fixture.problems.messages[.topApps] == "TakeOff could not read your chosen top apps, so it orders apps by use. Choose them again in Settings.")
        #expect(fixture.alerts.isEmpty)
        #expect(fixture.defaults.object(forKey: Settings.chosenTopAppsDefaultsKey) as? String == "garbage")
    }
}

@MainActor
struct SettingsWindowModelTests {
    private func makeModel(
        _ fixture: SettingsFixture,
        catalogState: @escaping () -> CatalogMonitor.State = { .ready(makeSnapshot([])) },
        isRunningFromAppBundle: Bool = true
    ) -> SettingsWindowModel {
        fixture.settings.activateShortcut()
        return SettingsWindowModel(
            settings: fixture.settings, catalogState: catalogState, isRunningFromAppBundle: isRunningFromAppBundle)
    }

    @Test func theSpelledOutLineFollowsTheShortcutInUse() {
        let fixture = SettingsFixture()
        let model = makeModel(fixture)
        #expect(model.spelledOutShortcutText == "Shift + Cmd + Space")
        model.startRecording()
        model.record(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(controlKey | optionKey))
        #expect(model.spelledOutShortcutText == "Ctrl + Option + K")
        model.startRecording()
        model.record(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(shiftKey))  // refused: Shift only
        #expect(model.spelledOutShortcutText == "Ctrl + Option + K")
    }

    @Test func aRecordedShortcutBecomesTheShortcut() throws {
        let fixture = SettingsFixture()
        let model = makeModel(fixture)
        #expect(model.shortcutText == "⇧⌘Space")
        model.startRecording()
        model.record(keyCode: UInt32(kVK_F5), modifiers: UInt32(controlKey))
        #expect(!model.isRecording)
        #expect(model.shortcutText == "⌃F5")
        #expect(model.shortcutMessage == nil)
        #expect(fixture.settings.shortcut == (try makeControlF5()))
    }

    @Test func aRecordingWithoutModifierIsRefusedAndTheOldShortcutStays() {
        let fixture = SettingsFixture()
        let model = makeModel(fixture)
        model.startRecording()
        model.record(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(shiftKey))
        #expect(model.shortcutText == "⇧⌘Space")
        #expect(model.shortcutMessage?.contains("needs Command, Control, or Option") == true)
        #expect(model.shortcutMessage?.contains("TakeOff still uses ⇧⌘Space") == true)
        #expect(fixture.registrar.registered == [.standard])
    }

    @Test func aRecordingMacOSRefusesSaysSoAndTheOldShortcutStays() throws {
        let fixture = SettingsFixture()
        let model = makeModel(fixture)
        fixture.registrar.refusedShortcuts = [try makeControlF5()]
        model.startRecording()
        model.record(keyCode: UInt32(kVK_F5), modifiers: UInt32(controlKey))
        #expect(model.shortcutText == "⇧⌘Space")
        #expect(model.shortcutMessage?.contains("another app or macOS already uses it") == true)
    }

    @Test func keysArriveOnlyWhileRecording() {
        let fixture = SettingsFixture()
        let model = makeModel(fixture)
        model.record(keyCode: UInt32(kVK_F5), modifiers: UInt32(controlKey))
        #expect(fixture.settings.shortcut == .standard)
        model.startRecording()
        model.cancelRecording()
        model.record(keyCode: UInt32(kVK_F5), modifiers: UInt32(controlKey))
        #expect(fixture.settings.shortcut == .standard)
    }

    @Test func aShortcutThatIsNotRegisteredIsFlaggedWhenTheWindowOpens() {
        let fixture = SettingsFixture()
        fixture.registrar.refusedShortcuts = [.standard]
        let model = makeModel(fixture)
        #expect(model.shortcutMessage == "⇧⌘Space is not working. Record another shortcut.")
    }

    /// Under `swift run` there is no bundle, so macOS refuses; the window shows it and the switch stays off.
    @Test func aLoginItemRefusalIsShownInTheWindow() {
        let fixture = SettingsFixture()
        fixture.loginItem.registerError = TestFailure(message: "Operation not permitted")
        let model = makeModel(fixture, isRunningFromAppBundle: false)
        model.setLaunchingAtLogin(true)
        #expect(!model.isLaunchingAtLogin)
        #expect(model.loginMessage?.contains("Operation not permitted") == true)
        #expect(model.loginMessage?.contains("not under swift run") == true)
    }

    @Test func aLoginItemAwaitingApprovalSaysWhereToApprove() {
        let fixture = SettingsFixture()
        fixture.loginItem.statusAfterRegistering = .requiresApproval
        let model = makeModel(fixture)
        model.setLaunchingAtLogin(true)
        #expect(model.loginMessage?.contains("Login Items") == true)
        fixture.loginItem.statusAfterRegistering = .enabled
        model.setLaunchingAtLogin(true)
        #expect(model.isLaunchingAtLogin)
        #expect(model.loginMessage == nil)
    }

    // MARK: Top apps

    private func makeApplication(_ name: String) -> InstalledApplication {
        InstalledApplication(identity: ApplicationIdentity(bundleIdentifier: "test.\(name)", path: "/Applications/\(name).app"), name: name)
    }

    private func makeReadyState(_ applications: [InstalledApplication]) -> () -> CatalogMonitor.State {
        { .ready(makeSnapshot(applications)) }
    }

    @Test func pickerListsEveryAppByNameWithNoneChosen() {
        let applications = ["Notes", "Calendar", "Big Calculator"].map(makeApplication)
        let model = makeModel(SettingsFixture(), catalogState: makeReadyState(applications))
        #expect(model.appPickerRows.map(\.application.name) == ["Big Calculator", "Calendar", "Notes"])
        #expect(model.appPickerRows.allSatisfy { !$0.isChosen && $0.isSelectable })
        #expect(model.chosenCountText == "0 of 10")
    }

    @Test func pickerFilterUsesLauncherMatching() {
        let applications = ["Notes", "Calendar", "Big Calculator"].map(makeApplication)
        let model = makeModel(SettingsFixture(), catalogState: makeReadyState(applications))
        model.appPickerQuery = "cal"
        #expect(Set(model.appPickerRows.map(\.application.name)) == ["Calendar", "Big Calculator"])
    }

    @Test func togglingAChoiceSavesItAndUpdatesTheCount() {
        let fixture = SettingsFixture()
        let applications = ["Notes", "Calendar", "Mail"].map(makeApplication)
        let model = makeModel(fixture, catalogState: makeReadyState(applications))
        model.toggleChoice(of: applications[1].identity)
        model.toggleChoice(of: applications[0].identity)
        #expect(fixture.settings.chosenTopApps == [applications[1].identity, applications[0].identity])
        #expect(model.chosenCountText == "2 of 10")
        #expect(model.chosenApplications == [applications[1], applications[0]])
        #expect(model.appPickerRows.filter(\.isChosen).map(\.application.name) == ["Calendar", "Notes"])
        model.toggleChoice(of: applications[1].identity)
        #expect(fixture.settings.chosenTopApps == [applications[0].identity])
        #expect(model.chosenCountText == "1 of 10")
    }

    @Test func atTheLimitUnchosenRowsAreNotSelectable() {
        let applications = (1...12).map { makeApplication("App \($0)") }
        let model = makeModel(SettingsFixture(), catalogState: makeReadyState(applications))
        applications.prefix(ChosenTopApps.limit).forEach { model.toggleChoice(of: $0.identity) }
        #expect(model.chosenCountText == "10 of 10")
        for row in model.appPickerRows {
            #expect(row.isSelectable == row.isChosen)
        }
        #expect(model.appPickerRows.filter(\.isChosen).count == 10)
    }

    @Test func uninstalledPicksDoNotCountTowardTheLimit() {
        let fixture = SettingsFixture()
        let applications = (1...12).map { makeApplication("App \($0)") }
        let ghost = makeApplication("Ghost").identity
        let installedPicks = applications.prefix(9).map(\.identity)
        fixture.settings.setChosenTopApps([ghost] + installedPicks)
        let model = makeModel(fixture, catalogState: makeReadyState(applications))
        #expect(model.chosenCountText == "9 of 10")
        #expect(model.appPickerRows.allSatisfy { $0.isSelectable })
        model.toggleChoice(of: applications[9].identity)
        #expect(fixture.settings.chosenTopApps == installedPicks + [applications[9].identity])
    }

    @Test func catalogStatusTextFollowsTheScan() {
        var state = CatalogMonitor.State.loading
        let model = makeModel(SettingsFixture(), catalogState: { state })
        #expect(model.catalogStatusText == "TakeOff is still scanning your apps.")
        state = .failed
        #expect(model.catalogStatusText == "TakeOff could not read your apps. Try Rescan Applications in the menu.")
        state = .ready(makeSnapshot([]))
        #expect(model.catalogStatusText == nil)
    }

    @Test func turningTheToggleOnAndOffKeepsThePicks() {
        let fixture = SettingsFixture()
        let applications = ["Notes", "Mail"].map(makeApplication)
        let model = makeModel(fixture, catalogState: makeReadyState(applications))
        model.setUsingChosenTopApps(true)
        model.toggleChoice(of: applications[0].identity)
        model.setUsingChosenTopApps(false)
        #expect(!model.isUsingChosenTopApps)
        #expect(fixture.settings.chosenTopApps == [applications[0].identity])
        model.setUsingChosenTopApps(true)
        #expect(model.isUsingChosenTopApps)
        #expect(model.chosenApplications == [applications[0]])
    }

    @Test func aRescanWhileThePickerIsOpenCannotPushPastTheLimit() {
        let fixture = SettingsFixture()
        let applications = (1...12).map { makeApplication("App \($0)") }
        let ghost = applications[11]
        let installedPicks = applications.prefix(9).map(\.identity)
        fixture.settings.setChosenTopApps([ghost.identity] + installedPicks)
        var installedApplications = Array(applications.prefix(11))
        let model = makeModel(fixture, catalogState: { .ready(makeSnapshot(installedApplications)) })
        model.showAppPicker()
        installedApplications = applications
        model.toggleChoice(of: applications[9].identity)
        #expect(fixture.settings.chosenTopApps == installedPicks + [applications[9].identity])
    }

    @Test func aPickThatVanishedWhileThePickerIsOpenIsRemovedNotAdded() {
        let fixture = SettingsFixture()
        let applications = ["Notes", "Mail", "Calendar"].map(makeApplication)
        fixture.settings.setChosenTopApps(applications.map(\.identity))
        var installedApplications = applications
        let model = makeModel(fixture, catalogState: { .ready(makeSnapshot(installedApplications)) })
        model.showAppPicker()
        installedApplications = Array(applications.dropFirst())
        model.toggleChoice(of: applications[0].identity)
        #expect(fixture.settings.chosenTopApps == applications.dropFirst().map(\.identity))
    }

    @Test func closingSettingsClosesThePicker() {
        let model = makeModel(SettingsFixture(), catalogState: makeReadyState([]))
        model.showAppPicker()
        #expect(model.isShowingAppPicker)
        model.closeAppPicker()
        #expect(!model.isShowingAppPicker)
        model.showAppPicker()
        model.refresh()
        #expect(!model.isShowingAppPicker)
    }
}
