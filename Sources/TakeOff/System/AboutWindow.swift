import AppKit
import SwiftUI

/// Shows the About window: opening it activates TakeOff, and closing it returns focus to the app used before.
@MainActor
final class AboutWindow: FocusReturningWindowController {
    /// The title bar text.
    override var windowTitle: String { "About TakeOff" }

    /// Hosts the About lines.
    override func makeContentViewController() -> NSViewController {
        NSHostingController(rootView: AboutView())
    }
}
