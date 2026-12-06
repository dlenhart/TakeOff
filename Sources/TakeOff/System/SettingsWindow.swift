import AppKit
import SwiftUI

/// Shows the settings window: opening it activates TakeOff, and closing it returns focus to the app used before.
@MainActor
final class SettingsWindow: FocusReturningWindowController {
    private let model: SettingsWindowModel

    /// Creates the controller; the window itself is made when first shown.
    ///
    /// `catalog` supplies the apps the picker lists.
    init(settings: Settings, catalog: CatalogMonitor, problems: ProblemReporter) {
        model = SettingsWindowModel(settings: settings, catalogState: { catalog.state })
        super.init(problems: problems)
    }

    /// Whether a shortcut is being recorded.
    var isRecording: Bool { model.isRecording }

    /// The title bar text.
    override var windowTitle: String { "TakeOff Settings" }

    /// Hosts the settings form.
    override func makeContentViewController() -> NSViewController {
        NSHostingController(rootView: SettingsView(model: model))
    }

    /// Shows current values.
    override func prepareToAppear() {
        model.refresh()
    }

    /// Stops any shortcut recording and closes the app picker, which would otherwise still be open on the next show.
    override func prepareToClose() {
        model.cancelRecording()
        model.closeAppPicker()
    }
}
