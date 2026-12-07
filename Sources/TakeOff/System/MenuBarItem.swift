import AppKit

/// The menu bar icon. Click toggles the launcher; right- or Control-click opens the menu, which lists any problems.
@MainActor
final class MenuBarItem: NSObject {
    private let presenter: LauncherPresenter
    private let catalog: CatalogMonitor
    private let problems: ProblemReporter
    private let statusItem: NSStatusItem
    private let settingsWindow: SettingsWindow
    private let helpWindow: HelpWindow
    private let aboutWindow: AboutWindow
    private let showCompanionWindow: (LauncherCompanionWindow) -> Void
    private var mouseDownMonitor: Any?
    private var mouseDownSnapshot: MenuBarClick.MouseDownSnapshot?

    /// Adds the item to the menu bar. `showCompanionWindow` opens Settings, Help or About from the menu.
    init(
        presenter: LauncherPresenter, settingsWindow: SettingsWindow, helpWindow: HelpWindow, aboutWindow: AboutWindow,
        showCompanionWindow: @escaping (LauncherCompanionWindow) -> Void, catalog: CatalogMonitor, problems: ProblemReporter
    ) {
        self.presenter = presenter
        self.settingsWindow = settingsWindow
        self.helpWindow = helpWindow
        self.aboutWindow = aboutWindow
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
        // System status items always have a button.
        guard let button = statusItem.button else { fatalError("The menu bar item has no button") }
        return button
    }

    private func configureButton() {
        button.title = ""
        // `showProblemState` sets the image.
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(buttonPressed)
        // Act on mouse-down so the timestamp matches the monitor's.
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    // Sees the click before the panel loses focus and closes.
    private func installMouseDownMonitor() {
        mouseDownMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, event.window != nil, event.window === statusItem.button?.window else { return event }
            mouseDownSnapshot = MenuBarClick.MouseDownSnapshot(isLauncherOpen: presenter.isOpen, eventTimestamp: event.timestamp)
            return event
        }
        guard mouseDownMonitor == nil else { return }
        problems.report(.internalFault, message: UserText.MenuBar.clickWatchFailed, isAlert: true)
    }

    private func showProblemState() {
        let messageCount = problems.messages.count
        guard messageCount > 0 else {
            button.image = MenuBarIcon.silhouette
            button.toolTip = UserText.MenuBar.tooltip
            button.setAccessibilityLabel(UserText.MenuBar.tooltip)
            return
        }
        button.image = MenuBarIcon.silhouetteWithWarning
        button.toolTip = UserText.MenuBar.problemTooltip(count: messageCount)
        button.setAccessibilityLabel(UserText.MenuBar.problemSummary(count: messageCount))
    }

    // MARK: Actions

    @objc private func buttonPressed() {
        // Consume it every time so a stale one can't decide a later click.
        let snapshot = mouseDownSnapshot
        mouseDownSnapshot = nil
        if problems.bringOpenAlertForward() { return }
        perform(clickAction(for: NSApplication.shared.currentEvent, snapshot: snapshot))
    }

    private func clickAction(for event: NSEvent?, snapshot: MenuBarClick.MouseDownSnapshot?) -> MenuBarClick.Action {
        let isMouseDown = event?.type == .leftMouseDown || event?.type == .rightMouseDown
        let wasLauncherOpen = MenuBarClick.wasLauncherOpen(
            snapshot: snapshot, actionEventTimestamp: event?.timestamp, isActionFromMouseDown: isMouseDown,
            isLauncherOpenNow: presenter.isOpen)
        let isMenuRequest = event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true
        return MenuBarClick.action(isMenuRequest: isMenuRequest, wasLauncherOpen: wasLauncherOpen)
    }

    private func perform(_ action: MenuBarClick.Action) {
        switch action {
        case .showMenu:
            presenter.dismiss()
            showMenu()
        case .dismissLauncher:
            presenter.dismiss()
        case .summonLauncher:
            // `toggle` would close an open launcher.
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
        // Set only for this click so left clicks still reach `buttonPressed`.
        statusItem.menu = MenuBarMenu.make(problemMessages: problems.orderedMessages, commands: commands)
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func openHelp() {
        showCompanionWindow(helpWindow)
    }

    @objc private func openAbout() {
        showCompanionWindow(aboutWindow)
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
