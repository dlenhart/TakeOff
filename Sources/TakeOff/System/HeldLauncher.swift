import AppKit

/// Adapter: the panel and presenter each hold half the launcher's state; this joins them.
@MainActor
final class HeldLauncher: HoldableLauncher {
    // Unowned: the composition root owns both.
    private unowned let panel: LauncherPanel
    private unowned let presenter: LauncherPresenter

    /// Wraps the panel and presenter without retaining them.
    init(panel: LauncherPanel, presenter: LauncherPresenter) {
        self.panel = panel
        self.presenter = presenter
    }

    /// From the presenter.
    var isOpen: Bool { presenter.isOpen }

    /// The panel's flag.
    var isHeldOpen: Bool {
        get { panel.isHeldOpen }
        set { panel.isHeldOpen = newValue }
    }

    /// Puts focus back in the search field.
    func takeTypingAgain() { panel.takeTypingAgain() }
}
