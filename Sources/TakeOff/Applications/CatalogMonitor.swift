import Foundation
import TakeOffCore

/// Keeps the in-memory application list current by running scans one at a time.
///
/// The latest good list survives a failed scan, so the launcher stays usable when a rescan goes wrong.
@MainActor
final class CatalogMonitor {
    /// What the monitor currently knows.
    enum State: Equatable {
        /// No scan has finished yet, or one is running after a failure.
        case loading
        /// The latest successful scan.
        case ready(CatalogSnapshot)
        /// A scan failed and no earlier list exists.
        case failed

        /// Whether a list of applications is held.
        var isReady: Bool {
            guard case .ready = self else { return false }
            return true
        }
    }

    private let catalog: any ApplicationCatalog
    private let problems: ProblemReporter
    private let onSnapshot: (CatalogSnapshot) -> Void
    private var scanTask: Task<Void, Never>?
    private var isRescanRequested = false
    private var hasFailedSinceLastSuccess = false

    /// Called after every failed scan, once `state` says what is left to show.
    var onFailure: (() -> Void)?

    /// Starts as `loading`; call `rescan` to begin the first scan.
    private(set) var state: State = .loading

    /// Creates a monitor over `catalog`; `onSnapshot` receives every successful scan.
    init(catalog: any ApplicationCatalog, problems: ProblemReporter, onSnapshot: @escaping (CatalogSnapshot) -> Void) {
        self.catalog = catalog
        self.problems = problems
        self.onSnapshot = onSnapshot
    }

    /// Starts a scan. Requests made while one runs collapse into exactly one more scan after it.
    func rescan() {
        guard scanTask == nil else {
            isRescanRequested = true
            return
        }
        showLoadingIfFailed()
        scanTask = Task { [weak self] in
            await self?.scanUntilNoRequestRemains()
        }
    }

    /// Returns once no scan is running or requested; tests use it to know the monitor is quiet.
    func waitUntilIdle() async {
        await scanTask?.value
    }

    /// A scan that starts from `failed` shows `loading`, whether it began with `rescan` or was queued behind another.
    private func showLoadingIfFailed() {
        if case .failed = state { state = .loading }
    }

    private func scanUntilNoRequestRemains() async {
        repeat {
            isRescanRequested = false
            await scanOnce()
        } while isRescanRequested
        scanTask = nil
    }

    private func scanOnce() async {
        // Also covers the extra scan queued behind a failing one, which `rescan` never saw start.
        showLoadingIfFailed()
        let snapshot: CatalogSnapshot
        do {
            snapshot = try await catalog.loadApplications()
        } catch {
            handleFailure(error)
            return
        }
        state = .ready(snapshot)
        hasFailedSinceLastSuccess = false
        problems.resolve(.catalog)
        reportOrResolve(.skippedLocations, paths: snapshot.skippedLocations, summary: "These folders could not be read, so some apps may be missing")
        reportOrResolve(.malformedBundles, paths: snapshot.malformedBundles, summary: "These apps could not be used")
        onSnapshot(snapshot)
    }

    private func handleFailure(_ error: Error) {
        let reason = (error as? CatalogError) == .unavailable ? "No application folder could be read." : error.localizedDescription
        // One alert per outage: repeated failures update the menu bar message without interrupting again.
        problems.report(.catalog, message: "Scanning for applications failed. \(reason)", isAlert: !hasFailedSinceLastSuccess)
        hasFailedSinceLastSuccess = true
        // The last good list is better than none; with no list, the panel needs to say so.
        if !state.isReady { state = .failed }
        onFailure?()
    }

    private func reportOrResolve(_ problem: Problem, paths: [String], summary: String) {
        guard !paths.isEmpty else {
            problems.resolve(problem)
            return
        }
        problems.report(problem, message: "\(summary): \(paths.joined(separator: ", "))", isAlert: false)
    }
}
