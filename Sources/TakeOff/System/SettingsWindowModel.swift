import Foundation
import Observation
import TakeOffCore

/// One line of the app picker: an installed app and whether it is picked.
struct AppPickerRow: Identifiable, Equatable {
    /// The installed app this row stands for.
    let application: InstalledApplication
    /// Whether the app is one of the user's picks.
    let isChosen: Bool
    /// Whether the checkbox may be changed: a pick can always be removed, an unpicked app only below the limit.
    let isSelectable: Bool

    /// The app's identity, which is what makes a row the same row across refreshes.
    var id: ApplicationIdentity { application.identity }
}

/// What the settings window shows, and the user's changes passed on to `Settings`.
///
/// Failures are shown in the window next to the control that caused them, never swallowed.
@MainActor
@Observable
final class SettingsWindowModel {
    @ObservationIgnored private let settings: Settings
    @ObservationIgnored private let catalogState: () -> CatalogMonitor.State
    @ObservationIgnored private let isRunningFromAppBundle: Bool

    /// The shortcut in use, as in "⇧⌘Space".
    private(set) var shortcutText = ""
    /// The shortcut in use in words, as in "Shift + Cmd + Space".
    private(set) var spelledOutShortcutText = ""
    /// Whether the recorder waits for the new key combination.
    private(set) var isRecording = false
    /// Why the shortcut does not work or the last recording was refused; nil when all is well.
    private(set) var shortcutMessage: String?
    /// Whether macOS opens TakeOff at login.
    private(set) var launchesAtLogin = false
    /// What went wrong or still needs doing with launch at login; nil when all is well.
    private(set) var loginMessage: String?

    /// Whether the user's picks rank ahead of the rest in the launcher.
    private(set) var isUsingChosenTopApps = false
    /// The picks that are installed, in the order picked; what the icon row shows.
    private(set) var chosenApplications: [InstalledApplication] = []
    /// Small icons for the picker and the icon row, drawn off the main thread.
    let smallIcons = SmallIconStore()
    /// Whether the app picker sheet is open.
    var isShowingAppPicker = false
    /// What the picker's filter field holds.
    var appPickerQuery = ""

    /// Creates a model over `settings`; `catalogState` is read whenever the apps are needed, so it is always current.
    ///
    /// `isRunningFromAppBundle` is false under `swift run`, where login items fail.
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

    /// Reads everything again from `Settings`; called each time the window opens.
    func refresh() {
        isRecording = false
        isShowingAppPicker = false
        showShortcutInUse()
        shortcutMessage = settings.isShortcutRegistered ? nil : "\(shortcutText) is not working. Record another shortcut."
        launchesAtLogin = settings.launchesAtLogin
        loginMessage = settings.isLaunchAtLoginAwaitingApproval ? Self.approvalMessage : nil
        refreshTopApps()
    }

    /// Reads the top-apps switch and picks again; the apps may have changed since the window last looked.
    private func refreshTopApps() {
        isUsingChosenTopApps = settings.isUsingChosenTopApps
        let identities = resolvedChosenIdentities()
        let applicationsByIdentity = Dictionary(uniqueKeysWithValues: installedApplications.map { ($0.identity, $0) })
        chosenApplications = identities.compactMap { applicationsByIdentity[$0] }
    }

    /// Waits for the next key combination.
    func startRecording() {
        isRecording = true
    }

    /// Stops waiting without changing the shortcut; does nothing when not recording.
    func cancelRecording() {
        guard isRecording else { return }
        isRecording = false
    }

    /// Closes the app picker sheet; does nothing when it is not open.
    func closeAppPicker() {
        isShowingAppPicker = false
    }

    /// Makes the recorded combination the shortcut, or says why it cannot be used and keeps the old one.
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
        let keptShortcut = settings.isShortcutRegistered
            ? "TakeOff still uses \(ShortcutText.text(for: settings.shortcut))." : "No shortcut is working."
        return "That shortcut cannot be used, because \(ShortcutProblemMessage.reason(for: error)). \(keptShortcut)"
    }

    /// Turns launch at login on or off, showing what macOS reports.
    func setLaunchesAtLogin(_ isEnabled: Bool) {
        defer { launchesAtLogin = settings.launchesAtLogin }
        do {
            try settings.setLaunchesAtLogin(isEnabled)
        } catch {
            let hint = isRunningFromAppBundle
                ? "Check System Settings > General > Login Items."
                : "Launch at login works only for TakeOff.app, not under swift run."
            loginMessage = "TakeOff could not change launch at login: \(error.localizedDescription) \(hint)"
            return
        }
        loginMessage = settings.isLaunchAtLoginAwaitingApproval ? Self.approvalMessage : nil
    }

    private static let approvalMessage = "macOS waits for your approval: allow TakeOff in System Settings > General > Login Items."

    // MARK: Top apps

    /// "N of 10": how many picks are installed, out of the most allowed.
    var chosenCountText: String { "\(chosenApplications.count) of \(ChosenTopApps.limit)" }

    /// Why the picker has no list to show; nil when the scan has finished.
    var catalogStatusText: String? {
        switch catalogState() {
        case .loading: "TakeOff is still scanning your apps."
        case .failed: "TakeOff could not read your apps. Try Rescan Applications in the menu."
        case .ready: nil
        }
    }

    /// Every installed app matching the filter, by the launcher's own matching, empty until the scan finishes.
    var appPickerRows: [AppPickerRow] {
        let chosenIdentities = Set(chosenApplications.map(\.identity))
        let isBelowLimit = chosenApplications.count < ChosenTopApps.limit
        return NameMatcher.matches(query: appPickerQuery, in: installedApplications, scores: [:]).map { application in
            let isChosen = chosenIdentities.contains(application.identity)
            return AppPickerRow(application: application, isChosen: isChosen, isSelectable: isChosen || isBelowLimit)
        }
    }

    /// Turns the top-apps ranking on or off; the picks stay stored either way.
    func setUsingChosenTopApps(_ isEnabled: Bool) {
        settings.setUsingChosenTopApps(isEnabled)
        refreshTopApps()
    }

    /// Opens the picker on fresh data, with an empty filter.
    func showAppPicker() {
        appPickerQuery = ""
        refreshTopApps()
        isShowingAppPicker = true
    }

    /// Adds the app to the picks, or removes it when already picked.
    ///
    /// Starts from the picks on display, so the limit check matches the rows the picker disabled even if a rescan
    /// changed the catalog meanwhile. Saving keeps only the installed picks: a pick whose app is not currently
    /// installed drops out, including an app in a folder the last scan could not read. Adding at the limit is a
    /// programming error: the picker disables those rows.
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
