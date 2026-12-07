import AppKit
import SwiftUI

/// The How to Use TakeOff window.
@MainActor
final class HelpWindow: FocusReturningWindowController {
    private let model: HelpWindowModel

    /// The window is created on first show.
    init(settings: Settings, problems: ProblemReporter) {
        model = HelpWindowModel(settings: settings)
        super.init(problems: problems)
    }

    /// Always false: there's no shortcut recorder here.
    var isRecording: Bool { false }

    /// The About button was clicked; the owner swaps this window for About.
    var onShowAbout: (() -> Void)?

    /// Title bar text.
    override var windowTitle: String { UserText.Windows.helpTitle }

    /// The help content. OK goes through `close()` so it behaves like the close button.
    override func makeContentViewController() -> NSViewController {
        NSHostingController(rootView: HelpView(
            model: model,
            onDismiss: { [weak self] in self?.close() },
            onShowAbout: { [weak self] in self?.onShowAbout?() }))
    }

    /// Picks up the current shortcut.
    override func prepareToAppear() {
        model.refresh()
    }
}
