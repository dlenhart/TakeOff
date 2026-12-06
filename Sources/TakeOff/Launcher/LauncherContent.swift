import TakeOffCore

/// What the panel shows. Everything except a carousel is a message in place of the selected name.
enum LauncherContent: Equatable {
    /// The first scan has not finished.
    case loading
    /// A scan finished and found nothing.
    case noApplications
    /// The typed text matches nothing.
    case noMatches
    /// The scan failed and there is no earlier list.
    case catalogFailed
    /// Applications to choose from.
    case carousel(LauncherSession)
}
