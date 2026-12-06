import AppKit
import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

@MainActor
struct CompositionRootTests {
    @MainActor
    private final class Parts {
        let source = ScriptedCatalog(blockedCallCount: 10)
        let repository = RecordingRepository()
        let recorder: DecodeRecorder
        let icons: IconCache
        let problems: ProblemReporter
        let root: CompositionRoot
        let log = EventLog()
        let deferredQueue: DeferredQueue
        let registrar = FakeHotKeyRegistrar()
        let temporaryDefaults = TemporaryDefaults()
        let isAlertOpen = Box(false)
        let folderWatch = FolderWatchStub()
        let globalShortcut: GlobalShortcut
        var alerts: [String] { log.alerts }

        init() throws {
            recorder = try DecodeRecorder()
            icons = IconCache(decoder: recorder.decoder)
            let queue = DeferredQueue()
            deferredQueue = queue
            problems = ProblemReporter(
                presentAlert: { [log] message in queue.enqueue { log.alerts.append(message) } },
                bringOpenAlertForward: { [log, isAlertOpen] in
                    guard isAlertOpen.value else { return false }
                    log.events.append("alert forward")
                    return true
                })
            let folderWatch = folderWatch
            globalShortcut = registrar.makeGlobalShortcut()
            root = CompositionRoot(
                applicationCatalog: source, launcher: RecordingLauncher(log: log), repository: repository,
                dateProvider: FixedDateProvider.november30th2026, icons: icons, problems: problems,
                globalShortcut: globalShortcut, defaults: temporaryDefaults.defaults,
                startWatchingFolders: { try folderWatch.start(onChange: $0) })
        }

        /// Presses the shortcut as macOS would deliver it.
        func pressShortcut() {
            globalShortcut.deliverPress()
        }

        func scan(_ result: Result<CatalogSnapshot, any Error>) async throws {
            root.catalog.rescan()
            guard await source.started.next() != nil else { throw TestFailure(message: "no scan started") }
            source.finishOldest(result)
            guard await finishes({ [root] in await root.catalog.waitUntilIdle() }) else { throw TestFailure(message: "the scan never ended") }
            guard await finishes({ [icons] in await icons.waitUntilIdle() }) else { throw TestFailure(message: "icons never finished") }
        }
    }

    /// The history names the app at its old path, so only reconciling before ranking puts it first.
    @Test func aScanReconcilesThenRanksThenPreparesIconsInRankedOrder() async throws {
        let parts = try Parts()
        let today = LaunchDay(date: FixedDateProvider.november30th2026.currentDate)
        var history = LaunchHistory()
        try history.add(9, for: ApplicationIdentity(bundleIdentifier: "test.Zed", path: "/Old/Zed.app"), on: today)
        try history.add(3, for: makeLauncherApplication("Mid").identity, on: today)
        parts.repository.loadResult = .success(history)
        parts.root.loadHistory()
        try await parts.scan(.success(makeSnapshot(["Abc", "Mid", "Zed"].map { makeLauncherApplication($0) })))
        #expect(parts.recorder.decodedPaths == ["Zed", "Mid", "Abc"].map { "/Applications/\($0).app" })
        #expect(parts.alerts.isEmpty)
    }

    @Test(arguments: [true, false])
    func bothScanOutcomesReachTheOpenPresenter(isSuccessful: Bool) async throws {
        let parts = try Parts()
        parts.root.loadHistory()
        var shown: [LauncherContent] = []
        var updates: [LauncherContent] = []
        parts.root.presenter.onShow = { shown.append($0) }
        parts.root.presenter.onUpdate = { content, _ in updates.append(content) }
        parts.root.presenter.toggle()
        try await parts.scan(isSuccessful ? .success(makeSnapshot([])) : .failure(CatalogError.unavailable))
        parts.root.presenter.dismiss()
        #expect(shown == [.loading])
        #expect(updates == [isSuccessful ? .noApplications : .catalogFailed])
    }

    // MARK: Chosen top apps

    /// A pick of the app with the lowest score is stored before start; only ranking with it first makes it decode first.
    @Test func storedPicksComeFirstInIconPreparation() async throws {
        let parts = try Parts()
        let today = LaunchDay(date: FixedDateProvider.november30th2026.currentDate)
        var history = LaunchHistory()
        try history.add(9, for: makeLauncherApplication("Zed").identity, on: today)
        try history.add(3, for: makeLauncherApplication("Mid").identity, on: today)
        parts.repository.loadResult = .success(history)
        parts.root.loadHistory()
        parts.root.settings.setUsingChosenTopApps(true)
        parts.root.settings.setChosenTopApps([makeLauncherApplication("Abc").identity])
        try await parts.scan(.success(makeSnapshot(["Abc", "Mid", "Zed"].map { makeLauncherApplication($0) })))
        #expect(parts.recorder.decodedPaths == ["Abc", "Zed", "Mid"].map { "/Applications/\($0).app" })
    }

    // MARK: Shortcut presses (D10) and the settings test

    @Test func aShortcutPressTogglesTheLauncher() throws {
        let parts = try Parts()
        parts.root.activateShortcut()
        #expect(parts.registrar.registered == [.standard])
        parts.root.presenter.onShow = { _ in parts.log.events.append("show") }
        parts.root.presenter.onHide = { parts.log.events.append("hide") }
        parts.pressShortcut()
        #expect(parts.root.presenter.isOpen)
        parts.pressShortcut()
        #expect(!parts.root.presenter.isOpen)
        #expect(parts.log.events == ["show", "hide"])
    }

    /// D10: the user must answer an open alert first, so a press brings it forward and leaves the launcher alone.
    @Test func aShortcutPressWhileAnAlertIsOpenBringsTheAlertForwardInstead() throws {
        let parts = try Parts()
        parts.root.activateShortcut()
        parts.isAlertOpen.value = true
        parts.pressShortcut()
        #expect(!parts.root.presenter.isOpen)
        #expect(parts.log.events == ["alert forward"])
    }

    @Test func aShortcutPressAlwaysTogglesTheLauncherWhenNoAlertIsOpen() throws {
        let parts = try Parts()
        parts.root.activateShortcut()
        parts.pressShortcut()
        #expect(parts.root.presenter.isOpen)
        parts.pressShortcut()
        #expect(!parts.root.presenter.isOpen)
    }

    @Test func aRefusedShortcutAtStartupAlertsAndShowsInTheMenuBarProblems() throws {
        let parts = try Parts()
        parts.registrar.refusedShortcuts = [.standard]
        parts.root.activateShortcut()
        parts.deferredQueue.runAll()
        #expect(parts.alerts.count == 1)
        #expect(parts.problems.messages[.shortcut] == parts.alerts.first)
    }

    // MARK: Folder notifications

    @Test func aFolderChangeRescans() async throws {
        let parts = try Parts()
        parts.root.loadHistory()
        parts.root.watchApplicationFolders()
        let onChange = try #require(parts.folderWatch.onChange)
        onChange()
        guard await parts.source.started.next() != nil else { throw TestFailure(message: "no scan started") }
        parts.source.finishOldest(.success(makeSnapshot([])))
        guard await finishes({ [root = parts.root] in await root.catalog.waitUntilIdle() }) else {
            throw TestFailure(message: "the scan never ended")
        }
        #expect(parts.root.catalog.state == .ready(makeSnapshot([])))
    }

    @Test func folderNotificationsThatCannotStartLeaveAMenuBarWarningWithoutAnAlert() throws {
        let parts = try Parts()
        parts.folderWatch.startError = FolderChangeNotifierError.streamStartFailed
        parts.root.watchApplicationFolders()
        parts.deferredQueue.runAll()
        #expect(parts.alerts.isEmpty)
        let message = try #require(parts.problems.messages[.folderNotifications])
        #expect(message.contains("Rescan Applications"))
    }

    @Test func aHistoryThatCannotBeUsedAlerts() throws {
        let parts = try Parts()
        parts.repository.loadResult = .failure(HistoryError.unreadable(movedTo: "/kept/here.json"))
        parts.root.loadHistory()
        parts.deferredQueue.runAll()
        #expect(parts.alerts.count == 1)
        #expect(try #require(parts.alerts.first).contains("/kept/here.json"))
        #expect(parts.problems.messages == [.history: parts.alerts[0]])
    }
}

struct HistoryProblemMessageTests {
    @Test func eachMessageSaysWhatHappenedAndWhatToDo() {
        let moved = HistoryProblemMessage.text(for: HistoryError.unreadable(movedTo: "/kept/here.json"))
        #expect(moved.contains("/kept/here.json") && moved.contains("ordering starts over"))

        let untouched = HistoryProblemMessage.text(for: HistoryError.unreadable(movedTo: nil))
        #expect(untouched.contains("will not be saved") && untouched.contains("reopen TakeOff"))

        let newer = HistoryProblemMessage.text(for: HistoryError.fromNewerVersion(7))
        #expect(newer.contains("format 7") && newer.contains("will not be saved") && newer.contains("Open the newer version"))

        let unwritable = HistoryProblemMessage.text(for: HistoryError.unwritable(reason: "The disk is full."))
        #expect(unwritable.contains("The disk is full.") && unwritable.contains("until TakeOff quits") && unwritable.contains("free disk space"))

        let other = HistoryProblemMessage.text(for: TestFailure(message: "odd"))
        #expect(other.contains("odd") && other.contains("will not be saved"))
    }
}

/// Stands for `FolderChangeNotifier.start`: keeps the change handler, or fails as told.
@MainActor
final class FolderWatchStub {
    var startError: (any Error)?
    private(set) var onChange: (@MainActor () -> Void)?

    func start(onChange: @escaping @MainActor () -> Void) throws {
        if let startError { throw startError }
        self.onChange = onChange
    }
}

/// Stands for the main run loop: holds deferred work until a test runs it, in the order it was queued.
@MainActor
final class DeferredQueue {
    private var pending: [@MainActor () -> Void] = []
    var pendingCount: Int { pending.count }

    func enqueue(_ work: @escaping @MainActor () -> Void) { pending.append(work) }

    func runAll() {
        while !pending.isEmpty { pending.removeFirst()() }
    }
}

@MainActor
final class Box<Value> {
    var value: Value
    init(_ value: Value) { self.value = value }
}
