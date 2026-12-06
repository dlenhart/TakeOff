import Foundation

/// Opens applications and is the only writer of launch history in memory.
///
/// The user's saved history must never be overwritten by accident, so saving stays off for the
/// run whenever the stored history could not be read and kept safe.
@MainActor public final class LaunchService {
    private static let retainedDays = 180

    private let launcher: any ApplicationLauncher
    private let repository: any LaunchHistoryRepository
    private let dateProvider: any DateProvider

    private var history = LaunchHistory()
    private var hasLoadedHistory = false
    private var isSavingEnabled = false

    /// Creates a service; call `loadHistory()` before the first launch.
    public init(
        launcher: any ApplicationLauncher,
        repository: any LaunchHistoryRepository,
        dateProvider: any DateProvider
    ) {
        self.launcher = launcher
        self.repository = repository
        self.dateProvider = dateProvider
    }

    /// Replaces the in-memory history with the stored one.
    ///
    /// On any error the history starts empty and the same error is rethrown. Saving stays enabled
    /// only after success or an unreadable history that was moved aside; otherwise a save would
    /// overwrite history the user may still recover.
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

    /// Opens the application, counts one launch today, prunes old days, then saves if saving is enabled.
    ///
    /// Nothing is recorded when opening throws. When saving throws, the new count stays in memory.
    /// Requires `loadHistory()` to have been called, since saving first would overwrite stored history.
    public func launch(_ application: InstalledApplication) async throws {
        precondition(hasLoadedHistory, "LaunchService.loadHistory() must be called before launch")
        try await launcher.open(application)

        // Everything below runs without suspending, so overlapping launches each see the other's count.
        let today = LaunchDay(date: dateProvider.currentDate)
        var updatedHistory = history
        try updatedHistory.add(1, for: application.identity, on: today)
        let oldestKeptDay = LaunchDay(daysSinceEpoch: today.daysSinceEpoch - Self.retainedDays)
        history = updatedHistory.pruned(before: oldestKeptDay)

        guard isSavingEnabled else { return }
        try repository.save(history)
    }

    /// Moves history of relocated apps onto their replacements, in memory only.
    ///
    /// Does nothing when any folder was skipped, because a missing app may only be unreadable.
    /// Not saved here; the next launch writes it.
    public func reconcile(with snapshot: CatalogSnapshot) {
        guard snapshot.skippedLocations.isEmpty else { return }
        history = history.reconciled(with: snapshot.applications)
    }

    /// Usage scores for the given applications as of the current date.
    public func scores(for applications: [InstalledApplication]) -> [ApplicationIdentity: Double] {
        UsageRanking.scores(for: applications, history: history, date: dateProvider.currentDate)
    }

    private static func isStoredHistorySafe(afterLoadFailure error: any Error) -> Bool {
        guard let historyError = error as? HistoryError,
              case .unreadable(let movedTo) = historyError else { return false }
        return movedTo != nil
    }
}
