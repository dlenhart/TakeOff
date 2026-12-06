import AppKit
import SwiftUI

/// The About window.
@MainActor
final class AboutWindow: FocusReturningWindowController {
    /// Title bar text.
    override var windowTitle: String { UserText.Windows.aboutTitle }

    /// The About content.
    override func makeContentViewController() -> NSViewController {
        NSHostingController(rootView: AboutView())
    }
}
