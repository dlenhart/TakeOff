import AppKit

/// A window that can sit over the launcher (Settings, Help, About).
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
    /// The app that gets focus back on close, if known.
    var previousApplication: NSRunningApplication? { get }
    /// Brings it forward.
    func show()
    /// Brings it forward in place of a closing window, taking over the app focus goes back to.
    func show(handingFocusBackTo application: NSRunningApplication?)
    /// Closes it if open.
    func close()
}

extension SettingsWindow: LauncherCompanionWindow {}
extension HelpWindow: LauncherCompanionWindow {}
extension AboutWindow: LauncherCompanionWindow {}
