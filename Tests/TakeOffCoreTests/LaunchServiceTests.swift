import Foundation
import Testing
import TakeOffCore

@MainActor struct LaunchServiceTests {
    private let now = Date(timeIntervalSince1970: 1_000 * 86_400 + 3_600)
    private let app = makeApplication("App")
    private let log = CallLog()
    private let launcher: FakeLauncher
    private let repository: FakeRepository
    private let clock: MutableDateProvider
    private let service: LaunchService

    init() {
        launcher = FakeLauncher(log: log)
        repository = FakeRepository(log: log)
        clock = MutableDateProvider(now)
        service = LaunchService(launcher: launcher, repository: repository, dateProvider: clock)
    }

    private var today: LaunchDay { LaunchDay(date: now) }

    private func day(daysAgo: Int) -> LaunchDay {
        LaunchDay(daysSinceEpoch: today.daysSinceEpoch - daysAgo)
    }

    private func history(_ entries: [(InstalledApplication, daysAgo: Int, count: Int)]) throws -> LaunchHistory {
        var history = LaunchHistory()
        for entry in entries {
            try history.add(entry.count, for: entry.0.identity, on: day(daysAgo: entry.daysAgo))
        }
        return history
    }

    private func score(of application: InstalledApplication) throws -> Double {
        try #require(service.scores(for: [application])[application.identity])
    }

    private func loadFailing<Failure: Error & Equatable>(with error: Failure) {
        repository.loadResult = .failure(error)
        #expect(throws: error) { try service.loadHistory() }
    }

    /// Starts a launch that stays suspended inside `open` until `resumeNextOpen()`.
    private func startHeldLaunch() async throws -> Task<Void, any Error> {
        launcher.isHoldingOpens = true
        let launch = Task { try await service.launch(app) }
        for _ in 0..<1_000 where launcher.heldOpenCount < 1 { await Task.yield() }
        try #require(launcher.heldOpenCount == 1)
        return launch
    }

    // MARK: Brief's tests

    @Test func successfulLaunchIsRecordedAndSaved() async throws {
        try service.loadHistory()
        try await service.launch(app)

        #expect(try score(of: app) == 1)
        #expect(log.events == ["open", "save"])
        #expect(repository.savedHistories.count == 1)
        let saved = try #require(repository.savedHistories.first)
        #expect(saved.counts(for: app.identity) == [today: 1])
    }

    @Test func failedLaunchIsNotRecorded() async throws {
        try service.loadHistory()
        launcher.openError = LaunchError.launchRejected(name: "App", reason: "no")

        await #expect(throws: LaunchError.launchRejected(name: "App", reason: "no")) {
            try await service.launch(app)
        }
        #expect(try score(of: app) == 0)
        #expect(repository.savedHistories.isEmpty)
        #expect(log.events == ["open"])
    }

    @Test func failedSaveThrowsButKeepsTheCount() async throws {
        try service.loadHistory()
        repository.saveError = HistoryError.unwritable(reason: "disk full")

        await #expect(throws: HistoryError.unwritable(reason: "disk full")) {
            try await service.launch(app)
        }
        #expect(log.events == ["open", "save"])
        #expect(try score(of: app) == 1)
    }

    @Test func newerHistoryDisablesSaving() async throws {
        loadFailing(with: HistoryError.fromNewerVersion(9))

        try await service.launch(app)

        #expect(repository.savedHistories.isEmpty)
        #expect(try score(of: app) == 1)
    }

    @Test func unmovableHistoryDisablesSaving() async throws {
        loadFailing(with: HistoryError.unreadable(movedTo: nil))

        try await service.launch(app)

        #expect(repository.savedHistories.isEmpty)
    }

    @Test func movedAsideHistoryStillAllowsSaving() async throws {
        loadFailing(with: HistoryError.unreadable(movedTo: "/tmp/history.bak"))

        try await service.launch(app)

        #expect(repository.savedHistories.count == 1)
        let saved = try #require(repository.savedHistories.first)
        #expect(saved.counts(for: app.identity) == [today: 1])
    }

    @Test func unreadableFolderDoesNotMoveHistory() throws {
        let oldApp = makeApplication("Old", bundleIdentifier: "shared.id", path: "/old/Old.app")
        let newApp = makeApplication("New", bundleIdentifier: "shared.id", path: "/new/New.app")
        repository.loadResult = .success(try history([(oldApp, 0, 3)]))
        try service.loadHistory()
        let scoresBefore = service.scores(for: [oldApp, newApp])

        service.reconcile(with: CatalogSnapshot(
            applications: [newApp],
            skippedLocations: ["/Applications/Utilities"],
            malformedBundles: []
        ))

        #expect(service.scores(for: [oldApp, newApp]) == scoresBefore)
        #expect(try score(of: newApp) == 0)
    }

    @Test func daysOlderThan180ArePrunedOnSave() async throws {
        repository.loadResult = .success(try history([(app, 181, 5), (app, 180, 7)]))
        try service.loadHistory()

        try await service.launch(app)

        let saved = try #require(repository.savedHistories.last)
        #expect(saved.counts(for: app.identity) == [day(daysAgo: 180): 7, today: 1])
    }

    // MARK: Decisions beyond the brief

    @Test func loadReplacesHistoryOnSuccess() throws {
        repository.loadResult = .success(try history([(app, 0, 2)]))
        try service.loadHistory()
        #expect(try score(of: app) == 2)

        repository.loadResult = .success(try history([(app, 0, 5)]))
        try service.loadHistory()
        #expect(try score(of: app) == 5)
    }

    @Test func failedLoadEmptiesHistoryAndRethrowsTheSameError() throws {
        repository.loadResult = .success(try history([(app, 0, 2)]))
        try service.loadHistory()

        repository.loadResult = .failure(HistoryError.fromNewerVersion(4))
        #expect(throws: HistoryError.fromNewerVersion(4)) { try service.loadHistory() }
        #expect(try score(of: app) == 0)
    }

    @Test func unknownLoadErrorDisablesSaving() async throws {
        loadFailing(with: FakeFailure())

        try await service.launch(app)

        #expect(repository.savedHistories.isEmpty)
    }

    @Test func successfulReloadReenablesSaving() async throws {
        loadFailing(with: HistoryError.fromNewerVersion(9))
        repository.loadResult = .success(LaunchHistory())
        try service.loadHistory()

        try await service.launch(app)

        #expect(repository.savedHistories.count == 1)
    }

    @Test func overlappingLaunchesBothCount() async throws {
        try service.loadHistory()
        launcher.isHoldingOpens = true

        let first = Task { try await service.launch(app) }
        let second = Task { try await service.launch(app) }
        for _ in 0..<1_000 where launcher.heldOpenCount < 2 { await Task.yield() }
        try #require(launcher.heldOpenCount == 2)
        launcher.resumeNextOpen()
        launcher.resumeNextOpen()
        try await first.value
        try await second.value

        #expect(try score(of: app) == 2)
        #expect(repository.savedHistories.last?.counts(for: app.identity) == [today: 2])
    }

    @Test func savedCountIsKeptWhenSavingFailsAndHistoryIsPruned() async throws {
        repository.loadResult = .success(try history([(app, 181, 5)]))
        try service.loadHistory()
        repository.saveError = HistoryError.unwritable(reason: "x")

        await #expect(throws: HistoryError.unwritable(reason: "x")) { try await service.launch(app) }

        // Pruned history, including the new count, is what stays in memory and was offered to save.
        #expect(repository.savedHistories.last?.counts(for: app.identity) == [today: 1])
        #expect(try score(of: app) == 1)
    }

    @Test func reconcileMovesHistoryWithoutSaving() throws {
        let oldApp = makeApplication("Old", bundleIdentifier: "shared.id", path: "/old/Old.app")
        let newApp = makeApplication("New", bundleIdentifier: "shared.id", path: "/new/New.app")
        repository.loadResult = .success(try history([(oldApp, 0, 3)]))
        try service.loadHistory()

        service.reconcile(with: CatalogSnapshot(
            applications: [newApp],
            skippedLocations: [],
            malformedBundles: []
        ))

        #expect(try score(of: newApp) == 3)
        #expect(repository.savedHistories.isEmpty)
    }

    @Test func malformedBundlesDoNotStopReconcile() throws {
        let oldApp = makeApplication("Old", bundleIdentifier: "shared.id", path: "/old/Old.app")
        let newApp = makeApplication("New", bundleIdentifier: "shared.id", path: "/new/New.app")
        repository.loadResult = .success(try history([(oldApp, 0, 3)]))
        try service.loadHistory()

        service.reconcile(with: CatalogSnapshot(
            applications: [newApp],
            skippedLocations: [],
            malformedBundles: ["/Applications/Broken.app"]
        ))

        #expect(try score(of: newApp) == 3)
    }

    @Test func scoresUseTheDateProvidersDate() throws {
        repository.loadResult = .success(try history([(app, 14, 4)]))
        try service.loadHistory()

        #expect(try score(of: app) == 2)
    }

    @Test func dateIsReadAfterOpenSucceeds() async throws {
        try service.loadHistory()
        let launch = try await startHeldLaunch()

        let nextDayStart = Double(today.daysSinceEpoch + 1) * 86_400
        clock.advance(to: Date(timeIntervalSince1970: nextDayStart + 10))
        launcher.resumeNextOpen()
        try await launch.value

        let nextDay = LaunchDay(daysSinceEpoch: today.daysSinceEpoch + 1)
        #expect(repository.savedHistories.last?.counts(for: app.identity) == [nextDay: 1])
    }

    @Test func reloadDuringOpenKeepsReloadedHistoryPlusTheLaunch() async throws {
        let otherApp = makeApplication("Other")
        repository.loadResult = .success(try history([(app, 1, 10)]))
        try service.loadHistory()
        let launch = try await startHeldLaunch()

        repository.loadResult = .success(try history([(otherApp, 2, 4)]))
        try service.loadHistory()
        launcher.resumeNextOpen()
        try await launch.value

        #expect(repository.savedHistories.count == 1)
        let saved = try #require(repository.savedHistories.first)
        #expect(saved.counts(for: app.identity) == [today: 1])
        #expect(saved.counts(for: otherApp.identity) == [day(daysAgo: 2): 4])
    }

    @Test func newerHistoryReloadDuringOpenDisablesSavingAndRethrows() async throws {
        try service.loadHistory()
        let launch = try await startHeldLaunch()

        repository.loadResult = .failure(HistoryError.fromNewerVersion(7))
        #expect(throws: HistoryError.fromNewerVersion(7)) { try service.loadHistory() }
        launcher.resumeNextOpen()
        try await launch.value

        #expect(repository.savedHistories.isEmpty)
    }

    @Test func movedAsideReloadDuringOpenSavesOnlyTheLaunch() async throws {
        repository.loadResult = .success(try history([(app, 1, 10)]))
        try service.loadHistory()
        let launch = try await startHeldLaunch()

        repository.loadResult = .failure(HistoryError.unreadable(movedTo: "/tmp/history.bak"))
        #expect(throws: HistoryError.unreadable(movedTo: "/tmp/history.bak")) { try service.loadHistory() }
        launcher.resumeNextOpen()
        try await launch.value

        #expect(repository.savedHistories.count == 1)
        let saved = try #require(repository.savedHistories.first)
        #expect(saved.counts(for: app.identity) == [today: 1])
    }
}
