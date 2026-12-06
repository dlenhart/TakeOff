import Foundation
import TakeOffCore

/// Finds installed apps by reading folders, off the main actor. The rules live in `ApplicationFolderScan`.
struct FolderApplicationCatalog: ApplicationCatalog {
    let roots: [URL]
    let individualApplications: [URL]
    private let displayName: @Sendable (String) -> String
    private let onScanStart: (@Sendable () -> Void)?

    /// The standard app folders, plus Finder.
    static let standard = FolderApplicationCatalog(
        roots: AppConstants.ApplicationFolders.systemRoots.map { URL(filePath: $0, directoryHint: .isDirectory) }
            + [FileManager.default.homeDirectoryForCurrentUser.appending(
                path: AppConstants.ApplicationFolders.userRootName, directoryHint: .isDirectory)],
        individualApplications: AppConstants.ApplicationFolders.individualApplications.map { URL(filePath: $0, directoryHint: .isDirectory) })

    /// Scans `roots` in order, plus `individualApplications` outside them.
    ///
    /// `displayName` maps a path to its Finder name; tests replace it because the real one registers bundles with
    /// Launch Services. `onScanStart` lets tests see which thread scans.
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

    /// Scans the folders; throws `CatalogError.unavailable` when no root can be read.
    /// `@concurrent` keeps the blocking reads off the main actor. Scans run one at a time, so this ties up at
    /// most one thread of the fixed-size global pool.
    @concurrent
    func loadApplications() async throws -> CatalogSnapshot {
        onScanStart?()
        var scan = ApplicationFolderScan(roots: roots, individualApplications: individualApplications, displayName: displayName)
        return try scan.run()
    }
}
