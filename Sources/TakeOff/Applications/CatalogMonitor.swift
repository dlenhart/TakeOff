import Foundation
import TakeOffCore

/// Keeps the app list current, one scan at a time. A failed scan keeps the last good list.
@MainActor
final class CatalogMonitor {
    /// What the monitor knows right now.
    enum State: Equatable {
        /// No scan has finished, or one is retrying after a failure.
        case loading
        /// The latest good scan.
        case ready(CatalogSnapshot)
        /// A scan failed and there's no earlier list.
        case failed

        /// Whether there's an app list.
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

    /// Called after each failed scan, once `state` is updated.
    var onFailure: (() -> Void)?

    /// Starts as `loading` until the first `rescan` finishes.
    private(set) var state: State = .loading

    /// `onSnapshot` gets every successful scan.
    init(catalog: any ApplicationCatalog, problems: ProblemReporter, onSnapshot: @escaping (CatalogSnapshot) -> Void) {
        self.catalog = catalog
        self.problems = problems
        self.onSnapshot = onSnapshot
    }

    /// Starts a scan. Requests during a scan collapse into one more scan afterwards.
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

    /// Returns when no scan is running or queued. For tests.
    func waitUntilIdle() async {
        await scanTask?.value
    }

    // A scan starting from `failed` shows `loading` again.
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
        // Covers a queued scan too, which `rescan` never saw start.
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
        reportOrResolve(.skippedLocations, paths: snapshot.skippedLocations, message: UserText.Catalog.skippedFolders)
        reportOrResolve(.malformedBundles, paths: snapshot.malformedBundles, message: UserText.Catalog.malformedBundles)
        onSnapshot(snapshot)
    }

    private func handleFailure(_ error: Error) {
        let reason = (error as? CatalogError) == .unavailable ? UserText.Catalog.noFolderReadable : error.localizedDescription
        // Alert once per outage; repeats only update the menu bar message.
        problems.report(.catalog, message: UserText.Catalog.scanFailed(reason: reason), isAlert: !hasFailedSinceLastSuccess)
        hasFailedSinceLastSuccess = true
        // Keep the last good list; with none, the panel shows the failure.
        if !state.isReady { state = .failed }
        onFailure?()
    }

    private func reportOrResolve(_ problem: Problem, paths: [String], message: ([String]) -> String) {
        guard !paths.isEmpty else {
            problems.resolve(problem)
            return
        }
        problems.report(problem, message: message(paths), isAlert: false)
    }
}
