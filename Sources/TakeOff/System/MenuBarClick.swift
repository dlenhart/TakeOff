import Foundation

/// Decides what a menu bar click does. Separate from `MenuBarItem` so it can be tested.
enum MenuBarClick {
    /// What a click does (when no alert is open).
    enum Action: Equatable {
        /// Right- or Control-click: close the launcher, show the menu.
        case showMenu
        /// It was open at mouse-down: keep it closed.
        case dismissLauncher
        /// It was closed at mouse-down: open it.
        case summonLauncher
    }

    /// Whether the launcher was open at mouse-down.
    struct MouseDownSnapshot: Equatable {
        /// Whether the launcher was open.
        let isLauncherOpen: Bool
        /// Matches the snapshot to the action it triggers.
        let eventTimestamp: TimeInterval
    }

    /// Whether the launcher counts as open for this click.
    /// Clicking the item closes the panel before the action runs, so only the mouse-down snapshot can tell. Without a
    /// matching mouse-down (e.g. VoiceOver), the current state is used.
    static func wasLauncherOpen(
        snapshot: MouseDownSnapshot?, actionEventTimestamp: TimeInterval?, isActionFromMouseDown: Bool, isLauncherOpenNow: Bool
    ) -> Bool {
        guard isActionFromMouseDown, let snapshot, snapshot.eventTimestamp == actionEventTimestamp else { return isLauncherOpenNow }
        return snapshot.isLauncherOpen
    }

    /// A menu request wins; otherwise toggle based on the earlier state.
    static func action(isMenuRequest: Bool, wasLauncherOpen: Bool) -> Action {
        if isMenuRequest { return .showMenu }
        return wasLauncherOpen ? .dismissLauncher : .summonLauncher
    }
}
