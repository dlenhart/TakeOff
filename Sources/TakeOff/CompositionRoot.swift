import Foundation
import TakeOffCore

/// Creates every part of TakeOff and wires them together.
@MainActor
final class CompositionRoot {
    private let applicationCatalog: any ApplicationCatalog
    private let problems: ProblemReporter
    private let service: LaunchService
    private let icons: IconCache
    private let globalShortcut: GlobalShortcut
    private let defaults: UserDefaults
    private let startWatchingFolders: (@escaping @MainActor () -> Void) throws -> Void
    private var menuBarItem: MenuBarItem?
    private var memoryPressureMonitor: MemoryPressureMonitor?

    /// Keeps the app list current.
    private(set) lazy var catalog = makeCatalog()
    /// Drives the panel.
    private(set) lazy var presenter = LauncherPresenter(
        service: service, catalog: catalog, problems: problems, outsideClicks: OutsideClickMonitor(problems: problems))
    /// The user's preferences; first used in `connectPanel`, after history and the scan start.
    private(set) lazy var settings = Settings(defaults: defaults, globalShortcut: globalShortcut, problems: problems)
    /// Shared by the menu and the gear so there's only ever one.
    private lazy var settingsWindow = SettingsWindow(settings: settings, catalog: catalog, problems: problems)
    /// Shared by the menu and the info button.
    private lazy var helpWindow = HelpWindow(settings: settings, problems: problems)
    /// Shared by the menu and How to Use's About button.
    private lazy var aboutWindow = AboutWindow(problems: problems)
    private lazy var panel = LauncherPanel(presenter: presenter, icons: icons, problems: problems)
    /// Keeps the launcher open behind Settings and Help opened from its buttons, and About opened from that Help.
    private lazy var companionCoordinator = LauncherCompanionCoordinator(
        launcher: HeldLauncher(panel: panel, presenter: presenter),
        windows: [settingsWindow, helpWindow, aboutWindow],
        handFocusBack: FocusHandback.handFocusBackAndAwaitDeactivation)

    /// Builds TakeOff over injected system parts. `startWatchingFolders` reports folder changes to its argument.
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

    /// Builds TakeOff over the real system.
    convenience init() {
        let hotKeys = CarbonHotKeys()
        let globalShortcut = GlobalShortcut(register: { try hotKeys.register($0) }, unregister: { hotKeys.unregister($0) })
        hotKeys.onPressed = { [weak globalShortcut] in globalShortcut?.deliverPress() }
        let folderChanges = FolderChangeNotifier(roots: FolderApplicationCatalog.standard.roots)
        self.init(
            applicationCatalog: FolderApplicationCatalog.standard,
            launcher: WorkspaceApplicationLauncher(),
            repository: JsonLaunchHistoryRepository(directory: AppConstants.dataFolder),
            dateProvider: SystemDateProvider(),
            icons: IconCache(),
            problems: ProblemReporter(presentAlert: ModalAlert.present, bringOpenAlertForward: ModalAlert.bringOpenAlertForward),
            globalShortcut: globalShortcut,
            defaults: .standard,
            startWatchingFolders: { try folderChanges.start(onChange: $0) })
    }

    /// Starts quietly in the menu bar: history, scan, shortcut, then the menu bar item.
    func start() {
        loadHistory()
        watchApplicationFolders()
        catalog.rescan()
        connectPanel()
        activateShortcut()
        watchMemoryPressure()
        menuBarItem = MenuBarItem(presenter: presenter, settingsWindow: settingsWindow, helpWindow: helpWindow, aboutWindow: aboutWindow,
            showCompanionWindow: { [weak self] in self?.companionCoordinator.showFromMenu($0) },
            catalog: catalog, problems: problems)
    }

    /// Loads history before any launch, reporting problems.
    func loadHistory() {
        do {
            try service.loadHistory()
        } catch {
            problems.report(.history, message: UserText.History.problem(for: error), isAlert: true)
        }
    }

    /// Rescans when the app folders change. A failure only warns in the menu bar, since Rescan still works.
    func watchApplicationFolders() {
        do {
            try startWatchingFolders { [weak self] in self?.catalog.rescan() }
        } catch {
            problems.report(.folderNotifications, message: UserText.Catalog.folderWatchFailed(error), isAlert: false)
        }
    }

    /// Gives the decoded icons back when macOS is short of memory; they're prepared again on the next summon.
    func watchMemoryPressure() {
        memoryPressureMonitor = MemoryPressureMonitor { [weak self] in self?.icons.releaseIcons() }
    }

    /// Routes shortcut presses, then registers the shortcut.
    func activateShortcut() {
        globalShortcut.onPressed = { [weak self] in self?.shortcutWasPressed() }
        settings.activateShortcut()
    }

    /// A shortcut press: surfaces an open alert, is ignored while recording, otherwise toggles the launcher.
    func shortcutWasPressed() {
        if problems.bringOpenAlertForward() { return }
        // While recording, the press is the new shortcut.
        if companionCoordinator.isShortcutIgnored { return }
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
        // Score after reconciling so moved apps keep their place.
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
        let aboutWindow = aboutWindow
        helpWindow.onShowAbout = { [weak companionCoordinator, weak helpWindow] in
            guard let helpWindow else { return }
            companionCoordinator?.replace(helpWindow, with: aboutWindow)
        }
        panel.onOpenSettings = { [weak companionCoordinator] in companionCoordinator?.openFromLauncher(settingsWindow) }
        panel.onOpenHelp = { [weak companionCoordinator] in companionCoordinator?.openFromLauncher(helpWindow) }
        // Evaluated lazily, after `start` has made the settings.
        presenter.prioritizedIdentities = { [weak self] in self?.settings.prioritizedIdentities(in: $0) ?? [] }
        settings.onTopAppsChange = { [weak self] in self?.presenter.rankingDidChange() }
        let icons = icons
        presenter.onShow = { [weak panel] in
            icons.prepareAgainIfReleased()
            panel?.show($0)
        }
        presenter.onUpdate = { [weak panel] in panel?.update($0, isAnimated: $1) }
        presenter.onHide = { [weak panel, weak companionCoordinator] in
            panel?.hide()
            companionCoordinator?.launcherDidClose()
        }
        presenter.onOutsideClickDismissal = { [weak companionCoordinator] in companionCoordinator?.launcherClosedByOutsideClick() }
        icons.onIconReady = { [weak panel] in panel?.redrawIcon(for: $0) }
    }
}
