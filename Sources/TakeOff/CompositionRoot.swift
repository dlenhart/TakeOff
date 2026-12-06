import Foundation
import TakeOffCore

/// Creates every part of TakeOff and connects them.
@MainActor
final class CompositionRoot {
    /// Where TakeOff keeps its history and its lock file: ~/Library/Application Support/TakeOff.
    static let dataFolder = URL.applicationSupportDirectory.appending(path: "TakeOff", directoryHint: .isDirectory)

    private let applicationCatalog: any ApplicationCatalog
    private let problems: ProblemReporter
    private let service: LaunchService
    private let icons: IconCache
    private let globalShortcut: GlobalShortcut
    private let defaults: UserDefaults
    private let startWatchingFolders: (@escaping @MainActor () -> Void) throws -> Void
    private var menuBarItem: MenuBarItem?

    /// Keeps the application list current; what it finds reaches the other parts through this type.
    private(set) lazy var catalog = makeCatalog()
    /// Drives the panel.
    private(set) lazy var presenter = LauncherPresenter(
        service: service, catalog: catalog, problems: problems, outsideClicks: OutsideClickMonitor(problems: problems))
    /// The user's preferences. Made on first use, which `start` makes in `connectPanel`, after the history and the scan.
    private(set) lazy var settings = Settings(defaults: defaults, globalShortcut: globalShortcut, problems: problems)
    /// The one Settings window, shared by the menu bar item and the panel's gear so it keeps its place between them.
    private lazy var settingsWindow = SettingsWindow(settings: settings, catalog: catalog, problems: problems)
    /// The one help window, shared by the menu bar item and the panel's info button.
    private lazy var helpWindow = HelpWindow(settings: settings, problems: problems)
    private lazy var panel = LauncherPanel(presenter: presenter, icons: icons, problems: problems)
    /// Keeps the launcher open behind Settings and Help when they are opened from the launcher's buttons.
    private lazy var companionCoordinator = LauncherCompanionCoordinator(
        launcher: HeldLauncher(panel: panel, presenter: presenter),
        windows: [settingsWindow, helpWindow],
        handFocusBack: LauncherCompanionCoordinator.handFocusBackAndAwaitDeactivation)

    /// Creates the parts over the given outside world.
    ///
    /// `startWatchingFolders` starts reporting changes in the application folders to its argument, and throws when it cannot.
    init(
        applicationCatalog: any ApplicationCatalog,
        launcher: any ApplicationLauncher,
        repository: any LaunchHistoryRepository,
        dateProvider: any DateProvider,
        icons: IconCache,
        problems: ProblemReporter,
        globalShortcut: GlobalShortcut,
        defaults: UserDefaults,
        startWatchingFolders: @escaping (@escaping @MainActor () -> Void) throws -> Void
    ) {
        self.applicationCatalog = applicationCatalog
        self.problems = problems
        self.icons = icons
        self.globalShortcut = globalShortcut
        self.defaults = defaults
        self.startWatchingFolders = startWatchingFolders
        service = LaunchService(launcher: launcher, repository: repository, dateProvider: dateProvider)
    }

    /// Creates the parts over the real Mac.
    convenience init() {
        let hotKeys = CarbonHotKeys()
        let globalShortcut = GlobalShortcut(register: { try hotKeys.register($0) }, unregister: { hotKeys.unregister($0) })
        hotKeys.onPressed = { [weak globalShortcut] in globalShortcut?.deliverPress() }
        let folderChanges = FolderChangeNotifier(roots: FolderApplicationCatalog.standard.roots)
        self.init(
            applicationCatalog: FolderApplicationCatalog.standard,
            launcher: WorkspaceApplicationLauncher(),
            repository: JsonLaunchHistoryRepository(directory: Self.dataFolder),
            dateProvider: SystemDateProvider(),
            icons: IconCache(),
            problems: ProblemReporter(presentAlert: ModalAlert.present, bringOpenAlertForward: ModalAlert.bringOpenAlertForward),
            globalShortcut: globalShortcut,
            defaults: .standard,
            startWatchingFolders: { try folderChanges.start(onChange: $0) })
    }

    /// Starts TakeOff quietly in the menu bar: history, catalog scan, shortcut, then the menu bar item.
    ///
    /// The launcher is not summoned; the shortcut or the menu bar item opens it.
    func start() {
        loadHistory()
        watchApplicationFolders()
        catalog.rescan()
        connectPanel()
        activateShortcut()
        menuBarItem = MenuBarItem(presenter: presenter, settingsWindow: settingsWindow, helpWindow: helpWindow,
            showCompanionWindow: { [weak self] in self?.companionCoordinator.showFromMenu($0) },
            catalog: catalog, problems: problems)
    }

    /// Loads the history and tells the user when it cannot be used; must come before any launch.
    func loadHistory() {
        do {
            try service.loadHistory()
        } catch {
            problems.report(.history, message: HistoryProblemMessage.text(for: error), isAlert: true)
        }
    }

    /// Rescans whenever the application folders change. A failure leaves a menu bar warning, not an alert:
    /// TakeOff still works, and Rescan in the menu picks up what changed.
    func watchApplicationFolders() {
        do {
            try startWatchingFolders { [weak self] in self?.catalog.rescan() }
        } catch {
            problems.report(
                .folderNotifications,
                message: "TakeOff cannot watch the application folders (\(error)), so apps installed or removed from now on "
                    + "appear only after Rescan Applications in this menu. Reopen TakeOff to try again.",
                isAlert: false)
        }
    }

    /// Routes shortcut presses, then registers the shortcut; a refusal is reported by `Settings`.
    func activateShortcut() {
        globalShortcut.onPressed = { [weak self] in self?.shortcutWasPressed() }
        settings.activateShortcut()
    }

    /// One press of the shortcut: an open alert is brought forward first, a recording Settings window ignores it, and otherwise the launcher toggles.
    func shortcutWasPressed() {
        if problems.bringOpenAlertForward() { return }
        // While Settings records a shortcut the press is its input, not a request to toggle the launcher.
        if companionCoordinator.shouldIgnoreShortcut { return }
        presenter.toggle()
    }

    private func makeCatalog() -> CatalogMonitor {
        let monitor = CatalogMonitor(catalog: applicationCatalog, problems: problems) { [weak self] snapshot in
            self?.catalogDidLoad(snapshot)
        }
        monitor.onFailure = { [weak self] in self?.presenter.catalogDidChange() }
        return monitor
    }

    private func catalogDidLoad(_ snapshot: CatalogSnapshot) {
        // Scores come after reconciling, so a moved app keeps its place in the order icons are loaded.
        service.reconcile(with: snapshot)
        let scores = service.scores(for: snapshot.applications)
        let prioritizedIdentities = settings.prioritizedIdentities(in: snapshot.applications)
        icons.prepare(NameMatcher.matches(query: "", in: snapshot.applications, scores: scores, prioritizedIdentities: prioritizedIdentities))
        presenter.catalogDidChange()
    }

    private func connectPanel() {
        let panel = panel
        let companionCoordinator = companionCoordinator
        let settingsWindow = settingsWindow
        let helpWindow = helpWindow
        panel.onOpenSettings = { [weak companionCoordinator] in companionCoordinator?.openFromLauncher(settingsWindow) }
        panel.onOpenHelp = { [weak companionCoordinator] in companionCoordinator?.openFromLauncher(helpWindow) }
        // Read only when called, which is after `start` has made the settings.
        presenter.prioritizedIdentities = { [weak self] in self?.settings.prioritizedIdentities(in: $0) ?? [] }
        settings.onTopAppsChange = { [weak self] in self?.presenter.rankingDidChange() }
        presenter.onShow = { [weak panel] in panel?.show($0) }
        presenter.onUpdate = { [weak panel] in panel?.update($0, isAnimated: $1) }
        presenter.onHide = { [weak panel, weak companionCoordinator] in
            panel?.hide()
            companionCoordinator?.launcherDidClose()
        }
        presenter.onOutsideClickDismissal = { [weak companionCoordinator] in companionCoordinator?.launcherClosedByOutsideClick() }
        icons.onIconReady = { [weak panel] in panel?.redrawIcon(for: $0) }
    }
}
