import Foundation
import ServiceManagement
import TakeOffCore

/// The user's preferences. Shortcut and top apps live in `UserDefaults`; launch at login is kept by macOS.
/// A shortcut is saved only after macOS accepts it.
@MainActor
final class Settings {
    /// JSON-encoded `Shortcut`.
    static let shortcutDefaultsKey = "shortcut"
    /// Bool.
    static let isUsingChosenTopAppsDefaultsKey = "usesChosenTopApps"
    /// JSON array of `ApplicationIdentity`.
    static let chosenTopAppsDefaultsKey = "chosenTopApps"

    private let defaults: UserDefaults
    private let globalShortcut: GlobalShortcut
    private let problems: ProblemReporter
    private let loginItem: any LoginItem

    /// The saved shortcut, or the standard one.
    private(set) var shortcut: Shortcut

    /// Whether the picks rank first.
    private(set) var isUsingChosenTopApps = false

    /// The saved picks in order; some may no longer be installed.
    private(set) var chosenTopApps: [ApplicationIdentity] = []

    /// Called after the top-app setting or picks change.
    var onTopAppsChange: (() -> Void)?

    /// Whether `shortcut` is actually registered.
    var isShortcutRegistered: Bool { globalShortcut.activeShortcut == shortcut }

    /// Whether launch at login is on.
    var isLaunchingAtLogin: Bool { loginItem.status == .enabled }

    /// On, but waiting for approval in System Settings.
    var isLaunchAtLoginAwaitingApproval: Bool { loginItem.status == .requiresApproval }

    /// Loads saved values. An unreadable shortcut is reported and left in storage.
    init(defaults: UserDefaults, globalShortcut: GlobalShortcut, problems: ProblemReporter, loginItem: any LoginItem = SMAppService.mainApp) {
        self.defaults = defaults
        self.globalShortcut = globalShortcut
        self.problems = problems
        self.loginItem = loginItem
        shortcut = .standard
        loadStoredShortcut()
        loadStoredTopApps()
    }

    /// Registers the shortcut at startup, reporting a refusal (the menu bar still works).
    func activateShortcut() {
        do {
            try globalShortcut.replace(with: shortcut)
        } catch {
            problems.report(.shortcut, message: UserText.ShortcutProblem.activationFailed(shortcut, error: error), isAlert: true)
        }
    }

    /// Registers then saves `newShortcut`; on refusal the old one stays.
    func changeShortcut(to newShortcut: Shortcut) throws {
        // Encode first so an unsaveable value is never registered.
        let encoded = try JSONEncoder().encode(newShortcut)
        try globalShortcut.replace(with: newShortcut)
        defaults.set(encoded, forKey: Self.shortcutDefaultsKey)
        shortcut = newShortcut
        problems.resolve(.shortcut)
    }

    /// Turns launch at login on or off; throws macOS's error.
    func setLaunchingAtLogin(_ isEnabled: Bool) throws {
        if isEnabled {
            try loginItem.register()
            return
        }
        try loginItem.unregister()
    }

    /// Turns top apps on or off; the picks are kept either way.
    func setUsingChosenTopApps(_ isEnabled: Bool) {
        defaults.set(isEnabled, forKey: Self.isUsingChosenTopAppsDefaultsKey)
        isUsingChosenTopApps = isEnabled
        onTopAppsChange?()
    }

    /// Saves the picks in order.
    func setChosenTopApps(_ identities: [ApplicationIdentity]) {
        precondition(identities.count <= ChosenTopApps.limit, "more than \(ChosenTopApps.limit) top apps chosen")
        do {
            defaults.set(try JSONEncoder().encode(identities), forKey: Self.chosenTopAppsDefaultsKey)
        } catch {
            preconditionFailure("identities are plain strings and always encode: \(error)")
        }
        chosenTopApps = identities
        // A fresh choice replaces whatever couldn't be read.
        problems.resolve(.topApps)
        onTopAppsChange?()
    }

    /// The installed picks in pick order, or none while top apps is off.
    func prioritizedIdentities(in applications: [InstalledApplication]) -> [ApplicationIdentity] {
        guard isUsingChosenTopApps else { return [] }
        return ChosenTopApps.resolve(chosenTopApps, in: applications)
    }

    private func loadStoredTopApps() {
        isUsingChosenTopApps = defaults.bool(forKey: Self.isUsingChosenTopAppsDefaultsKey)
        guard let storedValue = defaults.object(forKey: Self.chosenTopAppsDefaultsKey) else { return }
        do {
            guard let data = storedValue as? Data else { throw CocoaError(.coderReadCorrupt) }
            chosenTopApps = try JSONDecoder().decode([ApplicationIdentity].self, from: data)
        } catch {
            // Left in storage: it may be from a newer TakeOff.
            problems.report(.topApps, message: UserText.SettingsForm.topAppsUnreadable, isAlert: false)
        }
    }

    private func loadStoredShortcut() {
        guard let storedValue = defaults.object(forKey: Self.shortcutDefaultsKey) else { return }
        do {
            guard let data = storedValue as? Data else { throw CocoaError(.coderReadCorrupt) }
            shortcut = try JSONDecoder().decode(Shortcut.self, from: data)
        } catch {
            // Left in storage: it may be from a newer TakeOff.
            problems.report(.shortcut, message: UserText.ShortcutProblem.storedShortcutUnreadable(using: shortcut), isAlert: true)
        }
    }
}
