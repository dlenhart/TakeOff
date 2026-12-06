import AppKit
import TakeOffCore

/// Opens applications through NSWorkspace, in front of the user's current work.
@MainActor
final class WorkspaceApplicationLauncher: ApplicationLauncher {
    private let applicationExists: @MainActor (String) -> Bool
    private let openApplication: @MainActor (URL, NSWorkspace.OpenConfiguration) async throws -> Void

    /// Creates a launcher that uses the real file system and workspace.
    convenience init() {
        self.init(
            applicationExists: { FileManager.default.fileExists(atPath: $0) },
            openApplication: { url, configuration in
                _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            })
    }

    /// Creates a launcher with the existence check and the open call replaced, so tests never open anything.
    init(
        applicationExists: @escaping @MainActor (String) -> Bool,
        openApplication: @escaping @MainActor (URL, NSWorkspace.OpenConfiguration) async throws -> Void
    ) {
        self.applicationExists = applicationExists
        self.openApplication = openApplication
    }

    /// Opens `application`, throwing `applicationMissing` when it is gone and `launchRejected` when macOS refuses.
    func open(_ application: InstalledApplication) async throws {
        let path = application.identity.path
        guard applicationExists(path) else { throw LaunchError.applicationMissing(name: application.name) }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        do {
            try await openApplication(URL(filePath: path), configuration)
        } catch {
            // A launch that fails because the bundle vanished mid-way is a missing app, not a refusal.
            guard applicationExists(path) else { throw LaunchError.applicationMissing(name: application.name) }
            throw LaunchError.launchRejected(name: application.name, reason: error.localizedDescription)
        }
    }
}
