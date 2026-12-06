import Foundation

/// What one scan of the app folders found.
public struct CatalogSnapshot: Equatable, Sendable {
    /// Apps that were read successfully.
    public let applications: [InstalledApplication]
    /// Folders that couldn't be read, so a missing app may just be in one of them.
    public let skippedLocations: [String]
    /// Bundles that were found but couldn't be used.
    public let malformedBundles: [String]

    /// Creates a snapshot.
    public init(applications: [InstalledApplication], skippedLocations: [String], malformedBundles: [String]) {
        self.applications = applications
        self.skippedLocations = skippedLocations
        self.malformedBundles = malformedBundles
    }
}

/// Thrown when no snapshot can be made.
public enum CatalogError: Error, Equatable, Sendable {
    /// Nothing could be read.
    case unavailable
}

/// Thrown when an app can't be opened.
public enum LaunchError: Error, Equatable, Sendable {
    /// The app is gone from disk.
    case applicationMissing(name: String)
    /// macOS refused to open it.
    case launchRejected(name: String, reason: String)
}

/// Thrown when saved history can't be read or written.
public enum HistoryError: Error, Equatable, Sendable {
    /// The file couldn't be used; `movedTo` is where it was set aside, or nil if it stayed put.
    case unreadable(movedTo: String?)
    /// Written by a newer TakeOff, with this format version.
    case fromNewerVersion(Int)
    /// Couldn't be saved.
    case unwritable(reason: String)
}

/// Finds installed apps.
public protocol ApplicationCatalog: Sendable {
    /// Scans for apps. Unreadable folders go in the snapshot rather than being thrown.
    func loadApplications() async throws -> CatalogSnapshot
}

/// Opens apps.
@MainActor public protocol ApplicationLauncher {
    /// Opens the app; throws `LaunchError`.
    func open(_ application: InstalledApplication) async throws
}

/// Saves and loads launch history.
@MainActor public protocol LaunchHistoryRepository {
    /// Reads the saved history; throws `HistoryError`.
    func load() throws -> LaunchHistory
    /// Replaces the saved history; throws `HistoryError.unwritable`.
    func save(_ history: LaunchHistory) throws
}

/// The current time, injectable for tests.
public protocol DateProvider: Sendable {
    /// Now.
    var currentDate: Date { get }
}
