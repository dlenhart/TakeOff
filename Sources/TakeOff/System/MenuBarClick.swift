import Foundation

/// Decides what one press on the menu bar item does, from facts captured when it happened.
///
/// Kept apart from `MenuBarItem` so the rules can be tested without a status item or real events.
enum MenuBarClick {
    /// What a press does once no alert is open (an open alert always comes first).
    enum Action: Equatable {
        /// Right-click or Control-click: close the launcher and show the menu.
        case showMenu
        /// The launcher was open when the button went down: it stays closed.
        case dismissLauncher
        /// The launcher was closed when the button went down: open it.
        case summonLauncher
    }

    /// Whether the launcher was open at the instant the mouse went down on the item.
    struct MouseDownSnapshot: Equatable {
        /// Whether the launcher was open before the press could change it.
        let isLauncherOpen: Bool
        /// The mouse-down event's timestamp, which identifies it to the action it triggers.
        let eventTimestamp: TimeInterval
    }

    /// Whether the launcher counts as open for this press.
    ///
    /// Pressing the item takes key status from the panel, which closes it before the action runs; only the state
    /// captured at mouse-down tells "was open, so close" from "was closed, so open". The snapshot counts only for the
    /// mouse-down that triggered the action. A press with no mouse-down, as from VoiceOver, uses the current state.
    static func wasLauncherOpen(
        snapshot: MouseDownSnapshot?, actionEventTimestamp: TimeInterval?, isActionFromMouseDown: Bool, isLauncherOpenNow: Bool
    ) -> Bool {
        guard isActionFromMouseDown, let snapshot, snapshot.eventTimestamp == actionEventTimestamp else { return isLauncherOpenNow }
        return snapshot.isLauncherOpen
    }

    /// The action for a press: a menu request wins, then the launcher's state at the press decides.
    static func action(isMenuRequest: Bool, wasLauncherOpen: Bool) -> Action {
        if isMenuRequest { return .showMenu }
        return wasLauncherOpen ? .dismissLauncher : .summonLauncher
    }
}
