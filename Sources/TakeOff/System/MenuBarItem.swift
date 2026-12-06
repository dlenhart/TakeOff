import AppKit

/// The arrow-T in the menu bar: a click summons or dismisses the launcher, a right-click or Control-click opens the menu.
///
/// While a problem is unresolved the item adds a warning sign, and the menu lists the problems.
@MainActor
final class MenuBarItem: NSObject {
    private let presenter: LauncherPresenter
    private let catalog: CatalogMonitor
    private let problems: ProblemReporter
    private let statusItem: NSStatusItem
    private let settingsWindow: SettingsWindow
    private let helpWindow: HelpWindow
    private let showCompanionWindow: (LauncherCompanionWindow) -> Void
    private lazy var aboutWindow = AboutWindow(problems: problems)
    private var mouseDownMonitor: Any?
    private var mouseDownSnapshot: MenuBarClick.MouseDownSnapshot?

    /// Puts the item in the menu bar, showing the problems already reported.
    ///
    /// `showCompanionWindow` opens Settings or Help from the menu, floating it above a launcher that is held open.
    init(
        presenter: LauncherPresenter, settingsWindow: SettingsWindow, helpWindow: HelpWindow, showCompanionWindow: @escaping (LauncherCompanionWindow) -> Void,
        catalog: CatalogMonitor, problems: ProblemReporter
    ) {
        self.presenter = presenter
        self.settingsWindow = settingsWindow
        self.helpWindow = helpWindow
        self.showCompanionWindow = showCompanionWindow
        self.catalog = catalog
        self.problems = problems
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configureButton()
        installMouseDownMonitor()
        problems.onMessagesChange = { [weak self] in self?.showProblemState() }
        showProblemState()
    }

    isolated deinit {
        if let mouseDownMonitor { NSEvent.removeMonitor(mouseDownMonitor) }
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private var button: NSStatusBarButton {
        // A status item made by the system status bar always has a button; without one TakeOff could not be used.
        guard let button = statusItem.button else { fatalError("The menu bar item has no button") }
        return button
    }

    private func configureButton() {
        button.title = ""
        // The image is set by `showProblemState`, which also chooses the warning variant.
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(buttonPressed)
        // Acting on mouse-down matches the timestamp captured by the monitor below.
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    /// A local monitor sees the press before AppKit handles it, so before the panel loses key status and closes.
    private func installMouseDownMonitor() {
        mouseDownMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, event.window != nil, event.window === statusItem.button?.window else { return event }
            mouseDownSnapshot = MenuBarClick.MouseDownSnapshot(isLauncherOpen: presenter.isOpen, eventTimestamp: event.timestamp)
            return event
        }
        guard mouseDownMonitor == nil else { return }
        problems.report(
            .internalFault,
            message: "TakeOff could not watch clicks on its menu bar item, so a click while the launcher is open may reopen it. "
                + "Use the shortcut or Esc to close the launcher, and reopen TakeOff.",
            isAlert: true)
    }

    private func showProblemState() {
        let messageCount = problems.messages.count
        guard messageCount > 0 else {
            button.image = MenuBarIcon.silhouette
            button.toolTip = "TakeOff"
            button.setAccessibilityLabel("TakeOff")
            return
        }
        button.image = MenuBarIcon.silhouetteWithWarning
        let summary = messageCount == 1 ? "TakeOff has a problem" : "TakeOff has \(messageCount) problems"
        button.toolTip = "\(summary). Right-click for details."
        button.setAccessibilityLabel(summary)
    }

    // MARK: Actions

    @objc private func buttonPressed() {
        // Consumed on every press, so a stale snapshot (after dragging off the item) never decides a later one.
        let snapshot = mouseDownSnapshot
        mouseDownSnapshot = nil
        if problems.bringOpenAlertForward() { return }
        let event = NSApplication.shared.currentEvent
        let isMouseDown = event?.type == .leftMouseDown || event?.type == .rightMouseDown
        let wasLauncherOpen = MenuBarClick.wasLauncherOpen(
            snapshot: snapshot, actionEventTimestamp: event?.timestamp, isActionFromMouseDown: isMouseDown,
            isLauncherOpenNow: presenter.isOpen)
        let isMenuRequest = event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true
        switch MenuBarClick.action(isMenuRequest: isMenuRequest, wasLauncherOpen: wasLauncherOpen) {
        case .showMenu:
            presenter.dismiss()
            showMenu()
        case .dismissLauncher:
            presenter.dismiss()
        case .summonLauncher:
            // `toggle` closes an open launcher; a summon must only ever open it.
            guard !presenter.isOpen else { return }
            presenter.toggle()
        }
    }

    private func showMenu() {
        let commands = MenuBarMenu.Commands(
            target: self,
            openHelp: #selector(openHelp),
            openAbout: #selector(openAbout),
            openSettings: #selector(openSettings),
            rescan: #selector(rescan),
            quit: #selector(quit))
        // Assigned only for this press, so plain left clicks keep reaching `buttonPressed`.
        statusItem.menu = MenuBarMenu.make(problemMessages: problems.orderedMessages, commands: commands)
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openHelp() {
        showCompanionWindow(helpWindow)
    }

    @objc private func openAbout() {
        aboutWindow.show()
    }

    @objc private func openSettings() {
        showCompanionWindow(settingsWindow)
    }

    @objc private func rescan() {
        catalog.rescan()
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }
}
