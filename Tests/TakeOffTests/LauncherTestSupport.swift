import Foundation
import TakeOffCore
@testable import TakeOff

/// What happened, in order, across the fakes and the view closures of one test.
@MainActor
final class EventLog {
    var events: [String] = []
    /// The messages of every alert the user would have seen.
    var alerts: [String] = []
}

@MainActor
final class RecordingLauncher: ApplicationLauncher {
    var openError: (any Error)?
    private(set) var openedApplications: [InstalledApplication] = []
    private let log: EventLog

    init(log: EventLog) { self.log = log }

    func open(_ application: InstalledApplication) async throws {
        log.events.append("open")
        openedApplications.append(application)
        if let openError { throw openError }
    }
}

@MainActor
final class RecordingRepository: LaunchHistoryRepository {
    var loadResult: Result<LaunchHistory, any Error> = .success(LaunchHistory())
    var saveError: (any Error)?
    private(set) var savedHistories: [LaunchHistory] = []

    func load() throws -> LaunchHistory { try loadResult.get() }

    func save(_ history: LaunchHistory) throws {
        if let saveError { throw saveError }
        savedHistories.append(history)
    }
}

func makeLauncherApplication(_ name: String, path: String? = nil) -> InstalledApplication {
    InstalledApplication(
        identity: ApplicationIdentity(bundleIdentifier: "test.\(name)", path: path ?? "/Applications/\(name).app"), name: name)
}

func makeLauncherApplications(_ count: Int) -> [InstalledApplication] {
    (0..<count).map { makeLauncherApplication(String(format: "App%02d", $0)) }
}

func makeSnapshot(_ applications: [InstalledApplication]) -> CatalogSnapshot {
    CatalogSnapshot(applications: applications, skippedLocations: [], malformedBundles: [])
}

/// A presenter over fakes, whose view closures record what the panel would be told.
@MainActor
final class PresenterFixture {
    struct Update: Equatable {
        let content: LauncherContent
        let isAnimated: Bool
    }

    let log = EventLog()
    let source: ScriptedCatalog
    let launcher: RecordingLauncher
    let repository = RecordingRepository()
    let service: LaunchService
    let problems: ProblemReporter
    let catalog: CatalogMonitor
    let presenter: LauncherPresenter
    var alerts: [String] { log.alerts }
    private(set) var shown: [LauncherContent] = []
    private(set) var updates: [Update] = []
    private(set) var isMonitoringClicks = false
    private(set) var clickOutside: () -> Void = {}

    /// The first `heldScanCount` scans wait for `finishScan`.
    init(heldScanCount: Int = 10) throws {
        source = ScriptedCatalog(blockedCallCount: heldScanCount)
        launcher = RecordingLauncher(log: log)
        service = LaunchService(launcher: launcher, repository: repository, dateProvider: FixedDateProvider.november30th2026)
        try service.loadHistory()

        problems = ProblemReporter(presentAlert: { [log] in log.alerts.append($0) })
        var onSnapshot: () -> Void = {}
        catalog = CatalogMonitor(catalog: source, problems: problems, onSnapshot: { _ in onSnapshot() })

        var installClicks: (@escaping () -> Void) -> Void = { _ in }
        var removeClicks: () -> Void = {}
        presenter = LauncherPresenter(
            service: service, catalog: catalog, problems: problems,
            outsideClicks: OutsideClickMonitor(install: { installClicks($0) }, remove: { removeClicks() }))

        onSnapshot = { [weak self] in self?.presenter.catalogDidChange() }
        catalog.onFailure = { [weak self] in self?.presenter.catalogDidChange() }
        installClicks = { [weak self] onClick in
            self?.isMonitoringClicks = true
            self?.clickOutside = onClick
        }
        removeClicks = { [weak self] in self?.isMonitoringClicks = false }
        presenter.onShow = { [weak self] in
            self?.log.events.append("show")
            self?.shown.append($0)
        }
        presenter.onUpdate = { [weak self] in self?.updates.append(Update(content: $0, isAnimated: $1)) }
        presenter.onHide = { [weak self] in self?.log.events.append("hide") }
    }

    /// A fixture whose catalog already holds `applications`.
    static func ready(with applications: [InstalledApplication]) async throws -> PresenterFixture {
        let fixture = try PresenterFixture()
        try await fixture.scan(.success(makeSnapshot(applications)))
        return fixture
    }

    func scan(_ result: Result<CatalogSnapshot, any Error>) async throws {
        catalog.rescan()
        try await finishScan(result)
    }

    /// Finishes a scan that was already requested.
    func finishScan(_ result: Result<CatalogSnapshot, any Error>) async throws {
        guard await source.started.next() != nil else { throw TestFailure(message: "no scan started") }
        source.finishOldest(result)
        let catalog = catalog
        guard await finishes({ await catalog.waitUntilIdle() }) else { throw TestFailure(message: "the scan never ended") }
    }

    /// Opens the selected app and waits for the launch to be over.
    func launchSelected() async throws {
        presenter.openSelected()
        let presenter = presenter
        guard await finishes({ await presenter.waitUntilLaunchFinishes() }) else { throw TestFailure(message: "the launch never ended") }
    }

    /// The session in what the panel shows now.
    var shownSession: LauncherSession? {
        guard case .carousel(let session)? = updates.last?.content ?? shown.last else { return nil }
        return session
    }
}
