import Foundation
import ServiceManagement
import TakeOffCore

/// Owns the user's preferences: the shortcut and the chosen top apps, kept in `UserDefaults`, and launch at login, kept by macOS.
///
/// A shortcut is stored only after macOS accepted it, so the stored value is always one that worked.
@MainActor
final class Settings {
    /// The `UserDefaults` key of the stored shortcut, as JSON.
    static let shortcutDefaultsKey = "shortcut"
    /// The `UserDefaults` key of whether the user's chosen top apps are used, as a Bool.
    static let isUsingChosenTopAppsDefaultsKey = "usesChosenTopApps"
    /// The `UserDefaults` key of the stored top-app picks, as a JSON array of `ApplicationIdentity`.
    static let chosenTopAppsDefaultsKey = "chosenTopApps"

    private let defaults: UserDefaults
    private let globalShortcut: GlobalShortcut
    private let problems: ProblemReporter
    private let loginItem: any LoginItem

    /// The shortcut TakeOff uses: the stored one, or the standard one when none is stored or it cannot be read.
    private(set) var shortcut: Shortcut

    /// Whether the apps in `chosenTopApps` rank ahead of the rest. Off leaves the order to use alone.
    private(set) var isUsingChosenTopApps = false

    /// The picks as stored, in the user's order. Some may no longer be installed; `prioritizedIdentities(in:)` resolves them.
    private(set) var chosenTopApps: [ApplicationIdentity] = []

    /// Called after the toggle or the picks changed and were stored, so an open launcher can re-rank.
    var onTopAppsChange: (() -> Void)?

    /// Whether `shortcut` is registered with macOS, so pressing it reaches TakeOff.
    var isShortcutRegistered: Bool { globalShortcut.activeShortcut == shortcut }

    /// Whether macOS opens TakeOff at login.
    var launchesAtLogin: Bool { loginItem.status == .enabled }

    /// Whether launch at login is turned on but waits for the user's approval in System Settings.
    var isLaunchAtLoginAwaitingApproval: Bool { loginItem.status == .requiresApproval }

    /// Reads the stored shortcut; one that cannot be decoded is reported in an alert, kept in storage, and not used.
    init(defaults: UserDefaults, globalShortcut: GlobalShortcut, problems: ProblemReporter, loginItem: any LoginItem = SMAppService.mainApp) {
        self.defaults = defaults
        self.globalShortcut = globalShortcut
        self.problems = problems
        self.loginItem = loginItem
        shortcut = .standard
        loadStoredShortcut()
        loadStoredTopApps()
    }

    /// Registers the shortcut at startup. A refusal is reported, not thrown: TakeOff stays usable from the menu bar.
    func activateShortcut() {
        do {
            try globalShortcut.replace(with: shortcut)
        } catch {
            problems.report(.shortcut, message: ShortcutProblemMessage.activationFailed(shortcut, error: error), isAlert: true)
        }
    }

    /// Registers `newShortcut` and then stores it; when macOS refuses, the old shortcut stays registered and stored.
    func changeShortcut(to newShortcut: Shortcut) throws {
        // Encoded first, so a value that cannot be stored is never registered.
        let encoded = try JSONEncoder().encode(newShortcut)
        try globalShortcut.replace(with: newShortcut)
        defaults.set(encoded, forKey: Self.shortcutDefaultsKey)
        shortcut = newShortcut
        problems.resolve(.shortcut)
    }

    /// Turns launch at login on or off; throws what macOS reports, such as the refusal under `swift run`.
    func setLaunchesAtLogin(_ isEnabled: Bool) throws {
        if isEnabled {
            try loginItem.register()
            return
        }
        try loginItem.unregister()
    }

    /// Turns the chosen top apps on or off; the picks stay stored either way.
    func setUsingChosenTopApps(_ isEnabled: Bool) {
        defaults.set(isEnabled, forKey: Self.isUsingChosenTopAppsDefaultsKey)
        isUsingChosenTopApps = isEnabled
        onTopAppsChange?()
    }

    /// Stores the user's picks, in order; more than `ChosenTopApps.limit` is a programming error.
    func setChosenTopApps(_ identities: [ApplicationIdentity]) {
        precondition(identities.count <= ChosenTopApps.limit, "more than \(ChosenTopApps.limit) top apps chosen")
        do {
            defaults.set(try JSONEncoder().encode(identities), forKey: Self.chosenTopAppsDefaultsKey)
        } catch {
            preconditionFailure("identities are plain strings and always encode: \(error)")
        }
        chosenTopApps = identities
        // A fresh choice replaces what could not be read, so the stale report no longer applies.
        problems.resolve(.topApps)
        onTopAppsChange?()
    }

    /// The installed identities that rank first, in the user's order (first ticked is rank 1): the resolved picks while the toggle is on, none while it is off.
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
            // Left in storage like an unreadable shortcut: it may be from a newer TakeOff.
            problems.report(
                .topApps,
                message: "TakeOff could not read your chosen top apps, so it orders apps by use. Choose them again in Settings.",
                isAlert: false)
        }
    }

    private func loadStoredShortcut() {
        guard let storedValue = defaults.object(forKey: Self.shortcutDefaultsKey) else { return }
        do {
            guard let data = storedValue as? Data else { throw CocoaError(.coderReadCorrupt) }
            shortcut = try JSONDecoder().decode(Shortcut.self, from: data)
        } catch {
            // The stored value is left alone: it may be from a newer TakeOff, and overwriting it would lose it.
            problems.report(.shortcut, message: ShortcutProblemMessage.storedShortcutUnreadable(using: shortcut), isAlert: true)
        }
    }
}
