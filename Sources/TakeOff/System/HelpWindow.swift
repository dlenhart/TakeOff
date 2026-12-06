import AppKit
import SwiftUI

/// Shows the How to Use TakeOff window: opening it activates TakeOff, and closing it returns focus to the app used before.
@MainActor
final class HelpWindow: FocusReturningWindowController {
    private let model: HelpWindowModel

    /// Creates the controller; the window itself is made when first shown.
    init(settings: Settings, problems: ProblemReporter) {
        model = HelpWindowModel(settings: settings)
        super.init(problems: problems)
    }

    /// Never recording: the help window has no shortcut recorder, so it never needs the shortcut to be ignored.
    var isRecording: Bool { false }

    /// The title bar text.
    override var windowTitle: String { HelpText.windowTitle }

    /// Hosts the help text; OK closes through `close()` so `windowWillClose` and the launcher's coordinator run as for the close button.
    override func makeContentViewController() -> NSViewController {
        NSHostingController(rootView: HelpView(model: model, onDismiss: { [weak self] in self?.close() }))
    }

    /// Shows the shortcut in use now.
    override func prepareToAppear() {
        model.refresh()
    }
}
