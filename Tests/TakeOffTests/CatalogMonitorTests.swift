import Foundation
import Synchronization
import Testing
import TakeOffCore
@testable import TakeOff

/// A catalog whose first `blockedCallCount` scans wait for the test to finish them; later scans answer at once.
final class ScriptedCatalog: ApplicationCatalog, Sendable {
    private struct State {
        var callCount = 0
        var pending: [CheckedContinuation<CatalogSnapshot, Error>] = []
    }

    private let state = Mutex(State())
    private let blockedCallCount: Int
    /// Receives the number of each scan as it begins.
    let started = Mailbox<Int>()

    init(blockedCallCount: Int) { self.blockedCallCount = blockedCallCount }

    var callCount: Int { state.withLock { $0.callCount } }

    func loadApplications() async throws -> CatalogSnapshot {
        let callNumber = state.withLock { state -> Int in
            state.callCount += 1
            return state.callCount
        }
        guard callNumber <= blockedCallCount else { return CatalogSnapshot(applications: [], skippedLocations: [], malformedBundles: []) }
        return try await withCheckedThrowingContinuation { continuation in
            state.withLock { $0.pending.append(continuation) }
            started.send(callNumber)
        }
    }

    func finishOldest(_ result: Result<CatalogSnapshot, Error>) {
        let continuation = state.withLock { $0.pending.isEmpty ? nil : $0.pending.removeFirst() }
        continuation?.resume(with: result)
    }
}

struct TestFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor
struct CatalogMonitorTests {
    private final class Recorder {
        var alerts: [String] = []
        var snapshots: [CatalogSnapshot] = []
    }

    private let safari = InstalledApplication(
        identity: ApplicationIdentity(bundleIdentifier: "com.apple.Safari", path: "/Applications/Safari.app"), name: "Safari")

    private func snapshot(skipped: [String] = [], malformed: [String] = []) -> CatalogSnapshot {
        CatalogSnapshot(applications: [safari], skippedLocations: skipped, malformedBundles: malformed)
    }

    private func makeMonitor(
        _ catalog: ScriptedCatalog, _ recorder: Recorder
    ) -> (CatalogMonitor, ProblemReporter) {
        let problems = ProblemReporter(presentAlert: { recorder.alerts.append($0) })
        let monitor = CatalogMonitor(catalog: catalog, problems: problems, onSnapshot: { recorder.snapshots.append($0) })
        return (monitor, problems)
    }

    /// Starts a scan, lets it begin, finishes it with `result` and waits until the monitor is quiet.
    private func completeScan(
        _ monitor: CatalogMonitor, _ catalog: ScriptedCatalog, _ result: Result<CatalogSnapshot, Error>
    ) async throws {
        monitor.rescan()
        _ = try #require(await catalog.started.next())
        catalog.finishOldest(result)
        try await settle(monitor)
    }

    private func settle(_ monitor: CatalogMonitor) async throws {
        try #require(await finishes { await monitor.waitUntilIdle() }, "the monitor never became idle")
    }

    @Test func startsLoadingAndDoesNotScanUntilAsked() {
        let catalog = ScriptedCatalog(blockedCallCount: 1)
        let (monitor, _) = makeMonitor(catalog, Recorder())
        #expect(monitor.state == .loading)
        #expect(catalog.callCount == 0)
    }

    @Test func aSuccessfulScanBecomesReadyAndDeliversTheSnapshot() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 1)
        let recorder = Recorder()
        let (monitor, problems) = makeMonitor(catalog, recorder)
        try await completeScan(monitor, catalog, .success(snapshot()))
        #expect(monitor.state == .ready(snapshot()))
        #expect(recorder.snapshots == [snapshot()])
        #expect(problems.messages.isEmpty)
        #expect(recorder.alerts.isEmpty)
    }

    @Test func requestsMadeDuringAScanCollapseIntoExactlyOneMoreScan() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 2)
        let recorder = Recorder()
        let (monitor, _) = makeMonitor(catalog, recorder)
        monitor.rescan()
        #expect(try #require(await catalog.started.next()) == 1)
        monitor.rescan()
        monitor.rescan()
        catalog.finishOldest(.success(snapshot()))
        #expect(try #require(await catalog.started.next()) == 2)
        catalog.finishOldest(.success(snapshot()))
        try await settle(monitor)
        #expect(catalog.callCount == 2)
        #expect(recorder.snapshots.count == 2)
    }

    @Test func aRequestMadeDuringTheExtraScanQueuesAnother() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 2)
        let (monitor, _) = makeMonitor(catalog, Recorder())
        monitor.rescan()
        _ = try #require(await catalog.started.next())
        monitor.rescan()
        catalog.finishOldest(.success(snapshot()))
        _ = try #require(await catalog.started.next())
        monitor.rescan()
        catalog.finishOldest(.success(snapshot()))
        try await settle(monitor)
        #expect(catalog.callCount == 3)
    }

    @Test func aFailureWithoutAListBecomesFailedAndAlerts() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 1)
        let recorder = Recorder()
        let (monitor, problems) = makeMonitor(catalog, recorder)
        try await completeScan(monitor, catalog, .failure(CatalogError.unavailable))
        #expect(monitor.state == .failed)
        #expect(recorder.alerts.count == 1)
        #expect(problems.messages[.catalog] == recorder.alerts.first)
        #expect(recorder.snapshots.isEmpty)
    }

    @Test func aFailureAfterSuccessKeepsTheOldListAndAlerts() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 2)
        let recorder = Recorder()
        let (monitor, problems) = makeMonitor(catalog, recorder)
        try await completeScan(monitor, catalog, .success(snapshot()))
        try await completeScan(monitor, catalog, .failure(CatalogError.unavailable))
        #expect(monitor.state == .ready(snapshot()))
        #expect(recorder.alerts.count == 1)
        #expect(problems.messages[.catalog] != nil)
        #expect(recorder.snapshots == [snapshot()])
    }

    @Test func aQueuedScanBehindAFailingOneStartsFromLoading() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 2)
        let (monitor, _) = makeMonitor(catalog, Recorder())
        monitor.rescan()
        _ = try #require(await catalog.started.next())
        monitor.rescan()
        catalog.finishOldest(.failure(CatalogError.unavailable))
        _ = try #require(await catalog.started.next())
        #expect(monitor.state == .loading)
        catalog.finishOldest(.success(snapshot()))
        try await settle(monitor)
        #expect(monitor.state == .ready(snapshot()))
    }

    @Test func onlyTheFirstFailureSinceASuccessAlertsLaterOnesUpdateTheMessage() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 4)
        let recorder = Recorder()
        let (monitor, problems) = makeMonitor(catalog, recorder)
        try await completeScan(monitor, catalog, .failure(CatalogError.unavailable))
        try await completeScan(monitor, catalog, .failure(TestFailure(message: "second reason")))
        #expect(recorder.alerts.count == 1)
        #expect(try #require(problems.messages[.catalog]).contains("second reason"))

        try await completeScan(monitor, catalog, .success(snapshot()))
        try await completeScan(monitor, catalog, .failure(CatalogError.unavailable))
        #expect(recorder.alerts.count == 2)
    }

    @Test func aRescanFromFailedShowsLoadingThenResolvesTheProblemOnSuccess() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 2)
        let (monitor, problems) = makeMonitor(catalog, Recorder())
        try await completeScan(monitor, catalog, .failure(CatalogError.unavailable))
        monitor.rescan()
        #expect(monitor.state == .loading)
        _ = await catalog.started.next()
        catalog.finishOldest(.success(snapshot()))
        try await settle(monitor)
        #expect(monitor.state == .ready(snapshot()))
        #expect(problems.messages[.catalog] == nil)
    }

    @Test func skippedAndMalformedAreReportedQuietlyNamingThePathsThenResolved() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 2)
        let recorder = Recorder()
        let (monitor, problems) = makeMonitor(catalog, recorder)
        try await completeScan(monitor, catalog, .success(snapshot(skipped: ["/Locked"], malformed: ["/Odd.app", "/Worse.app"])))
        #expect(try #require(problems.messages[.skippedLocations]).contains("/Locked"))
        let malformedMessage = try #require(problems.messages[.malformedBundles])
        #expect(malformedMessage.contains("/Odd.app") && malformedMessage.contains("/Worse.app"))
        #expect(recorder.alerts.isEmpty)

        try await completeScan(monitor, catalog, .success(snapshot()))
        #expect(problems.messages[.skippedLocations] == nil)
        #expect(problems.messages[.malformedBundles] == nil)
    }

    @Test func theFailureCallbackRunsAfterTheStateIsSetAndOnlyForFailures() async throws {
        let catalog = ScriptedCatalog(blockedCallCount: 3)
        let (monitor, _) = makeMonitor(catalog, Recorder())
        var statesAtFailure: [CatalogMonitor.State] = []
        monitor.onFailure = { statesAtFailure.append(monitor.state) }
        try await completeScan(monitor, catalog, .failure(CatalogError.unavailable))
        #expect(statesAtFailure == [.failed])
        try await completeScan(monitor, catalog, .success(snapshot()))
        #expect(statesAtFailure == [.failed])
        try await completeScan(monitor, catalog, .failure(CatalogError.unavailable))
        #expect(statesAtFailure == [.failed, .ready(snapshot())])
        monitor.onFailure = nil
    }
}
