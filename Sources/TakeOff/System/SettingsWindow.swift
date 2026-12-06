import AppKit
import SwiftUI

/// The Settings window.
@MainActor
final class SettingsWindow: FocusReturningWindowController {
    private let model: SettingsWindowModel

    /// The window is created on first show; `catalog` supplies the picker's apps.
    init(settings: Settings, catalog: CatalogMonitor, problems: ProblemReporter) {
        model = SettingsWindowModel(settings: settings, catalogState: { catalog.state })
        super.init(problems: problems)
    }

    /// Whether a shortcut is being recorded.
    var isRecording: Bool { model.isRecording }

    /// Title bar text.
    override var windowTitle: String { UserText.Windows.settingsTitle }

    /// The form.
    override func makeContentViewController() -> NSViewController {
        NSHostingController(rootView: SettingsView(model: model))
    }

    /// Loads current values.
    override func prepareToAppear() {
        model.refresh()
    }

    /// Stops recording and closes the picker so neither is still open next time.
    override func prepareToClose() {
        model.cancelRecording()
        model.closeAppPicker()
    }
}
