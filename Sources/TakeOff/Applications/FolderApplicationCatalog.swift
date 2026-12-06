import Foundation
import TakeOffCore

/// Finds installed applications by reading folders, off the main actor.
///
/// The search rules (depth, links, packages, duplicates) live in `ApplicationFolderScan`; this type
/// only names what to scan.
struct FolderApplicationCatalog: ApplicationCatalog {
    let roots: [URL]
    let individualApplications: [URL]
    private let displayName: @Sendable (String) -> String
    private let onScanStart: (@Sendable () -> Void)?

    /// The system, user and Finder locations the launcher offers by default.
    static let standard = FolderApplicationCatalog(
        roots: [
            URL(filePath: "/Applications", directoryHint: .isDirectory),
            URL(filePath: "/System/Applications", directoryHint: .isDirectory),
            FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory),
        ],
        individualApplications: [URL(filePath: "/System/Library/CoreServices/Finder.app", directoryHint: .isDirectory)])

    /// Creates a catalog over `roots` (searched three levels deep, in order) and applications outside them.
    ///
    /// `displayName` turns a bundle path into its Finder name. The default asks the system, which also registers
    /// the bundle with Launch Services, so tests that fabricate bundles substitute a pure function.
    /// `onScanStart` runs on the scanning thread before any file is read; tests use it to see where scans run.
    init(
        roots: [URL], individualApplications: [URL],
        displayName: @escaping @Sendable (String) -> String = { FileManager.default.displayName(atPath: $0) },
        onScanStart: (@Sendable () -> Void)? = nil
    ) {
        self.roots = roots
        self.individualApplications = individualApplications
        self.displayName = displayName
        self.onScanStart = onScanStart
    }

    /// Scans the folders. Unreadable folders and unusable bundles are reported in the snapshot.
    ///
    /// Throws `CatalogError.unavailable` when no root could be read at all.
    ///
    /// `@concurrent` runs the blocking file reads on the global pool, which has one thread per core and
    /// does not grow. A scan therefore holds one of those threads, and so does a decode in `IconCache`;
    /// production cannot exceed these two because `CatalogMonitor` runs one scan at a time and
    /// `IconCache` one decode at a time.
    @concurrent
    func loadApplications() async throws -> CatalogSnapshot {
        onScanStart?()
        var scan = ApplicationFolderScan(roots: roots, individualApplications: individualApplications, displayName: displayName)
        return try scan.run()
    }
}
