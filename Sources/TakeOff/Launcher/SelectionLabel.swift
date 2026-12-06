import Foundation
import TakeOffCore

/// The text under the carousel.
struct SelectionLabel: Equatable {
    /// The app name, or a message in its place.
    let title: String
    /// The app's folder, only when another listed app has the same name.
    let folder: String

    /// The text for `content`.
    init(_ content: LauncherContent) {
        switch content {
        case .loading: self.init(title: UserText.Launcher.loading)
        case .noApplications: self.init(title: UserText.Launcher.noApplications)
        case .noMatches: self.init(title: UserText.Launcher.noMatches)
        case .catalogFailed: self.init(title: UserText.Launcher.catalogFailed)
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
        // Same-named apps match the same queries, so the filtered list is enough.
        let isNameShared = session.layout.applications.contains { $0.name == selected.name && $0.identity != selected.identity }
        self.init(title: selected.name, folder: isNameShared ? Self.containingFolder(ofPath: selected.identity.path) : "")
    }

    private static func containingFolder(ofPath path: String) -> String {
        let folder = (path as NSString).deletingLastPathComponent
        return (folder as NSString).abbreviatingWithTildeInPath
    }
}
