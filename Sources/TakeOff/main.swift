import AppKit

/// Starts TakeOff once AppKit is ready to show windows, unless another copy already runs.
@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    /// Held for the life of the process: it owns the lock that keeps a second copy out.
    private let secondCopyGuard = SecondCopyGuard(dataFolder: CompositionRoot.dataFolder)
    private var compositionRoot: CompositionRoot?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let isAnotherCopyRunning: Bool
        do {
            isAnotherCopyRunning = try secondCopyGuard.isAnotherCopyRunning()
        } catch {
            quit(
                heading: "TakeOff could not start",
                message: "TakeOff could not create its lock file in ~/Library/Application Support/TakeOff (\(error.localizedDescription)). "
                    + "It is needed so that two copies never overwrite the history. Check that folder's permissions, then open TakeOff again.")
            return
        }
        guard !isAnotherCopyRunning else {
            quit(
                heading: "TakeOff is already running",
                message: "Use the TakeOff icon in the menu bar, or the shortcut. To restart TakeOff, choose Quit TakeOff from the TakeOff icon's menu first.")
            return
        }
        // Made only after the check, so a second copy never touches the history.
        let compositionRoot = CompositionRoot()
        self.compositionRoot = compositionRoot
        compositionRoot.start()
    }

    private func quit(heading: String, message: String) {
        ModalAlert.showBeforeQuitting(heading: heading, message: message)
        NSApplication.shared.terminate(nil)
    }
}

// Not shown in the Dock, and no menu bar of its own. Held here because the application keeps its delegate weakly.
let applicationDelegate = ApplicationDelegate()
// In TakeOff.app, LSUIElement already makes the policy .accessory, and setting the policy it already has returns false;
// only under `swift run` (no Info.plist, so .regular) does the set call do anything. A false from a real change is fatal.
let isAccessory = NSApplication.shared.activationPolicy() == .accessory || NSApplication.shared.setActivationPolicy(.accessory)
guard isAccessory else { fatalError("macOS refused to run TakeOff as an accessory app") }
NSApplication.shared.delegate = applicationDelegate
NSApplication.shared.run()
