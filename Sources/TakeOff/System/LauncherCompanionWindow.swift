import AppKit

/// A window that can sit over the launcher (Settings, Help).
@MainActor
protocol LauncherCompanionWindow: AnyObject {
    /// Whether it's on screen.
    var isVisible: Bool { get }
    /// Whether it's recording a shortcut.
    var isRecording: Bool { get }
    /// Whether it floats above the launcher.
    var isFloatingAboveLauncher: Bool { get set }
    /// Whether closing hands focus back itself.
    var isHandingFocusBackOnClose: Bool { get set }
    /// Called on close with the app the user came from.
    var onClose: ((NSRunningApplication?) -> Void)? { get set }
    /// Brings it forward.
    func show()
    /// Closes it if open.
    func close()
}

extension SettingsWindow: LauncherCompanionWindow {}
extension HelpWindow: LauncherCompanionWindow {}
