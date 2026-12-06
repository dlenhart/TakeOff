import Foundation
import Observation
import TakeOffCore

/// One row in the app picker.
struct AppPickerRow: Identifiable, Equatable {
    /// The app.
    let application: InstalledApplication
    /// Whether it's picked.
    let isChosen: Bool
    /// Picks can always be unticked; others only below the limit.
    let isSelectable: Bool

    /// The app's identity.
    var id: ApplicationIdentity { application.identity }
}

/// State for the Settings window; passes changes on to `Settings`. Errors appear next to the control that caused them.
@MainActor
@Observable
final class SettingsWindowModel {
    @ObservationIgnored private let settings: Settings
    @ObservationIgnored private let catalogState: () -> CatalogMonitor.State
    @ObservationIgnored private let isRunningFromAppBundle: Bool

    /// e.g. "⇧⌘Space".
    private(set) var shortcutText = ""
    /// e.g. "Shift + Cmd + Space".
    private(set) var spelledOutShortcutText = ""
    /// Waiting for a new key combination.
    private(set) var isRecording = false
    /// Why the shortcut isn't working or was refused.
    private(set) var shortcutMessage: String?
    /// Whether launch at login is on.
    private(set) var isLaunchingAtLogin = false
    /// A launch-at-login error or pending approval.
    private(set) var loginMessage: String?

    /// Whether picks rank first.
    private(set) var isUsingChosenTopApps = false
    /// Installed picks in order, for the icon row.
    private(set) var chosenApplications: [InstalledApplication] = []
    /// Icons for the picker and icon row.
    let smallIcons = SmallIconStore()
    /// Whether the picker is open.
    var isShowingAppPicker = false
    /// The picker's filter text.
    var appPickerQuery = ""

    /// `catalogState` is read on demand. `isRunningFromAppBundle` is false under `swift run`, where login items fail.
    init(
        settings: Settings,
        catalogState: @escaping () -> CatalogMonitor.State,
        isRunningFromAppBundle: Bool = Bundle.main.bundleIdentifier != nil
    ) {
        self.settings = settings
        self.catalogState = catalogState
        self.isRunningFromAppBundle = isRunningFromAppBundle
        refresh()
    }

    /// Reloads from `Settings`; called each time the window opens.
    func refresh() {
        isRecording = false
        isShowingAppPicker = false
        showShortcutInUse()
        shortcutMessage = settings.isShortcutRegistered ? nil : UserText.SettingsForm.shortcutNotWorking(shortcutText)
        isLaunchingAtLogin = settings.isLaunchingAtLogin
        loginMessage = settings.isLaunchAtLoginAwaitingApproval ? UserText.SettingsForm.launchAtLoginAwaitingApproval : nil
        refreshTopApps()
    }

    // The installed apps may have changed since last time.
    private func refreshTopApps() {
        isUsingChosenTopApps = settings.isUsingChosenTopApps
        let identities = resolvedChosenIdentities()
        let applicationsByIdentity = Dictionary(uniqueKeysWithValues: installedApplications.map { ($0.identity, $0) })
        chosenApplications = identities.compactMap { applicationsByIdentity[$0] }
    }

    /// Starts recording.
    func startRecording() {
        isRecording = true
    }

    /// Stops recording without changing anything.
    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
    }

    /// Closes the picker.
    func closeAppPicker() {
        isShowingAppPicker = false
    }

    /// Uses the recorded combination, or explains why not and keeps the old one.
    func record(keyCode: UInt32, modifiers: UInt32) {
        guard isRecording else { return }
        isRecording = false
        do {
            try settings.changeShortcut(to: Shortcut(keyCode: keyCode, modifiers: modifiers))
            shortcutMessage = nil
        } catch {
            shortcutMessage = refusalMessage(for: error)
        }
        showShortcutInUse()
    }

    private func showShortcutInUse() {
        shortcutText = ShortcutText.text(for: settings.shortcut)
        spelledOutShortcutText = ShortcutText.spelledOutText(for: settings.shortcut)
    }

    private func refusalMessage(for error: any Error) -> String {
        let keptShortcutText = settings.isShortcutRegistered ? ShortcutText.text(for: settings.shortcut) : nil
        return UserText.SettingsForm.shortcutRefused(reason: UserText.ShortcutProblem.reason(for: error), keptShortcutText: keptShortcutText)
    }

    /// Turns launch at login on or off.
    func setLaunchingAtLogin(_ isEnabled: Bool) {
        defer { isLaunchingAtLogin = settings.isLaunchingAtLogin }
        do {
            try settings.setLaunchingAtLogin(isEnabled)
        } catch {
            loginMessage = UserText.SettingsForm.launchAtLoginFailed(error, isRunningFromAppBundle: isRunningFromAppBundle)
            return
        }
        loginMessage = settings.isLaunchAtLoginAwaitingApproval ? UserText.SettingsForm.launchAtLoginAwaitingApproval : nil
    }

    // MARK: Top apps

    /// e.g. "3 of 10".
    var chosenCountText: String { UserText.TopApps.chosenCount(chosenApplications.count) }

    /// Why there's no list yet; nil once the scan is done.
    var catalogStatusText: String? {
        switch catalogState() {
        case .loading: UserText.TopApps.stillScanning
        case .failed: UserText.TopApps.scanFailed
        case .ready: nil
        }
    }

    /// Installed apps matching the filter, using the launcher's matching.
    var appPickerRows: [AppPickerRow] {
        let chosenIdentities = Set(chosenApplications.map(\.identity))
        let isBelowLimit = chosenApplications.count < ChosenTopApps.limit
        return NameMatcher.matches(query: appPickerQuery, in: installedApplications, scores: [:]).map { application in
            let isChosen = chosenIdentities.contains(application.identity)
            return AppPickerRow(application: application, isChosen: isChosen, isSelectable: isChosen || isBelowLimit)
        }
    }

    /// Turns top apps on or off; the picks are kept.
    func setUsingChosenTopApps(_ isEnabled: Bool) {
        settings.setUsingChosenTopApps(isEnabled)
        refreshTopApps()
    }

    /// Opens the picker fresh, with an empty filter.
    func showAppPicker() {
        appPickerQuery = ""
        refreshTopApps()
        isShowingAppPicker = true
    }

    /// Ticks or unticks an app. Works from the picks on screen so the limit matches the disabled rows; saving
    /// keeps only installed picks.
    func toggleChoice(of identity: ApplicationIdentity) {
        var identities = chosenApplications.map(\.identity)
        if let index = identities.firstIndex(of: identity) {
            identities.remove(at: index)
        } else {
            precondition(identities.count < ChosenTopApps.limit, "more than \(ChosenTopApps.limit) top apps chosen")
            identities.append(identity)
        }
        settings.setChosenTopApps(identities)
        refreshTopApps()
    }

    private var installedApplications: [InstalledApplication] {
        guard case .ready(let snapshot) = catalogState() else { return [] }
        return snapshot.applications
    }

    private func resolvedChosenIdentities() -> [ApplicationIdentity] {
        ChosenTopApps.resolve(settings.chosenTopApps, in: installedApplications)
    }
}
