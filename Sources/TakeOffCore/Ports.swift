import Foundation

/// What a scan of the application folders found.
public struct CatalogSnapshot: Equatable, Sendable {
    /// The applications whose bundles were read successfully.
    public let applications: [InstalledApplication]
    /// Folders that could not be read; their apps may be missing, so absence proves nothing.
    public let skippedLocations: [String]
    /// Bundles that were found but unusable; they never make the scan incomplete.
    public let malformedBundles: [String]

    /// Creates a snapshot from the three outcomes of one scan.
    public init(applications: [InstalledApplication], skippedLocations: [String], malformedBundles: [String]) {
        self.applications = applications
        self.skippedLocations = skippedLocations
        self.malformedBundles = malformedBundles
    }
}

/// Raised when the catalog cannot produce a snapshot.
public enum CatalogError: Error, Equatable, Sendable {
    /// No snapshot could be produced at all.
    case unavailable
}

/// Raised when an application cannot be launched.
public enum LaunchError: Error, Equatable, Sendable {
    /// The application is no longer on disk.
    case applicationMissing(name: String)
    /// The system refused to open the application.
    case launchRejected(name: String, reason: String)
}

/// Raised when stored launch history cannot be read or written.
public enum HistoryError: Error, Equatable, Sendable {
    /// The stored history could not be parsed; `movedTo` is where it was kept, nil if it could not be moved aside.
    case unreadable(movedTo: String?)
    /// The stored history was written by a newer version, identified by the associated version number.
    case fromNewerVersion(Int)
    /// The history could not be written, for the given reason.
    case unwritable(reason: String)
}

/// Finds the installed applications.
public protocol ApplicationCatalog: Sendable {
    /// Scans for applications; folders it cannot read are reported in the snapshot, not thrown.
    func loadApplications() async throws -> CatalogSnapshot
}

/// Opens applications.
@MainActor public protocol ApplicationLauncher {
    /// Opens the application, throwing `LaunchError` when it cannot be opened.
    func open(_ application: InstalledApplication) async throws
}

/// Persists launch history.
@MainActor public protocol LaunchHistoryRepository {
    /// Reads the stored history, throwing `HistoryError` when it cannot be used.
    func load() throws -> LaunchHistory
    /// Replaces the stored history, throwing `HistoryError.unwritable` on failure.
    func save(_ history: LaunchHistory) throws
}

/// Supplies the current time, so tests control the clock.
public protocol DateProvider: Sendable {
    /// The current instant.
    var currentDate: Date { get }
}
