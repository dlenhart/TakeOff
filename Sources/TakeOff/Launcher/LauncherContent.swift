import TakeOffCore

/// What the panel shows. Everything but `carousel` is a message where the app name goes.
enum LauncherContent: Equatable {
    /// The first scan is still running.
    case loading
    /// The scan found no apps.
    case noApplications
    /// Nothing matches the typed text.
    case noMatches
    /// The scan failed with no earlier list.
    case catalogFailed
    /// Apps to choose from.
    case carousel(LauncherSession)
}
