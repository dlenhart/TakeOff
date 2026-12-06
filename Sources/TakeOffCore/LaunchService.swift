import Foundation

/// Opens apps and owns the in-memory launch history.
///
/// If the saved history couldn't be read and set aside safely, saving stays off for the run so it's never overwritten.
@MainActor public final class LaunchService {
    private static let retainedDays = 180

    private let launcher: any ApplicationLauncher
    private let repository: any LaunchHistoryRepository
    private let dateProvider: any DateProvider

    private var history = LaunchHistory()
    private var hasLoadedHistory = false
    private var isSavingEnabled = false

    /// Call `loadHistory()` before the first launch.
    public init(
        launcher: any ApplicationLauncher,
        repository: any LaunchHistoryRepository,
        dateProvider: any DateProvider
    ) {
        self.launcher = launcher
        self.repository = repository
        self.dateProvider = dateProvider
    }

    /// Loads the saved history. On error, starts empty and rethrows; saving stays on only if the bad file was moved aside.
    public func loadHistory() throws {
        hasLoadedHistory = true
        do {
            history = try repository.load()
            isSavingEnabled = true
        } catch {
            history = LaunchHistory()
            isSavingEnabled = Self.isStoredHistorySafe(afterLoadFailure: error)
            throw error
        }
    }

    /// Opens the app, then records today's launch, prunes old days and saves.
    /// Nothing is recorded if opening fails; if saving fails the count stays in memory.
    public func launch(_ application: InstalledApplication) async throws {
        precondition(hasLoadedHistory, "LaunchService.loadHistory() must be called before launch")
        try await launcher.open(application)

        // No suspension points from here on, so overlapping launches can't lose a count.
        let today = LaunchDay(date: dateProvider.currentDate)
        var updatedHistory = history
        try updatedHistory.add(1, for: application.identity, on: today)
        let oldestKeptDay = LaunchDay(daysSinceEpoch: today.daysSinceEpoch - Self.retainedDays)
        history = updatedHistory.pruned(before: oldestKeptDay)

        guard isSavingEnabled else { return }
        try repository.save(history)
    }

    /// Carries history over to moved apps, in memory; the next launch saves it.
    /// Skipped if any folder was unreadable, since a "missing" app may just be hidden there.
    public func reconcile(with snapshot: CatalogSnapshot) {
        guard snapshot.skippedLocations.isEmpty else { return }
        history = history.reconciled(with: snapshot.applications)
    }

    /// Usage scores as of now.
    public func scores(for applications: [InstalledApplication]) -> [ApplicationIdentity: Double] {
        UsageRanking.scores(for: applications, history: history, date: dateProvider.currentDate)
    }

    private static func isStoredHistorySafe(afterLoadFailure error: any Error) -> Bool {
        guard let historyError = error as? HistoryError,
              case .unreadable(let movedTo) = historyError else { return false }
        return movedTo != nil
    }
}
