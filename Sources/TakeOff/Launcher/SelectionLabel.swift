import Foundation
import TakeOffCore

/// The words under the carousel for what it shows.
struct SelectionLabel: Equatable {
    /// The application name, or the message shown in its place.
    let title: String
    /// The containing folder, only when another listed application has the same name; otherwise empty.
    let folder: String

    /// Creates the words for `content`.
    init(_ content: LauncherContent) {
        switch content {
        case .loading: self.init(title: "Loading apps")
        case .noApplications: self.init(title: "No apps found")
        case .noMatches: self.init(title: "No matching apps")
        case .catalogFailed: self.init(title: "Apps could not be loaded")
        case .carousel(let session): self.init(session)
        }
    }

    private init(title: String, folder: String = "") {
        self.title = title
        self.folder = folder
    }

    private init(_ session: LauncherSession) {
        guard let selected = session.selectedApplication else {
            preconditionFailure("a carousel always has a selected application")
        }
        // Applications with the same name match the same queries, so the filtered list is enough to find them.
        let isNameShared = session.layout.applications.contains { $0.name == selected.name && $0.identity != selected.identity }
        self.init(title: selected.name, folder: isNameShared ? Self.containingFolder(ofPath: selected.identity.path) : "")
    }

    private static func containingFolder(ofPath path: String) -> String {
        let folder = (path as NSString).deletingLastPathComponent
        return (folder as NSString).abbreviatingWithTildeInPath
    }
}
