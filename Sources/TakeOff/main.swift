import AppKit

/// Starts TakeOff once AppKit is ready, unless another copy is running.
@MainActor
final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    /// Holds the single-instance lock for the life of the process.
    private let secondCopyGuard = SecondCopyGuard(dataFolder: AppConstants.dataFolder)
    private var compositionRoot: CompositionRoot?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let isAnotherCopyRunning: Bool
        do {
            isAnotherCopyRunning = try secondCopyGuard.isAnotherCopyRunning()
        } catch {
            quit(heading: UserText.Startup.couldNotStartHeading, message: UserText.Startup.lockFileFailed(error.localizedDescription))
            return
        }
        guard !isAnotherCopyRunning else {
            quit(heading: UserText.Startup.alreadyRunningHeading, message: UserText.Startup.alreadyRunning)
            return
        }
        // Created only after the check, so a second copy never touches the history.
        let compositionRoot = CompositionRoot()
        self.compositionRoot = compositionRoot
        compositionRoot.start()
    }

    private func quit(heading: String, message: String) {
        ModalAlert.showBeforeQuitting(heading: heading, message: message)
        NSApplication.shared.terminate(nil)
    }
}

// Kept here because NSApplication holds its delegate weakly.
let applicationDelegate = ApplicationDelegate()
// No Dock icon or menu bar. TakeOff.app is already accessory via LSUIElement, and re-setting the same policy returns
// false, so only call the setter under `swift run`.
let isAccessory = NSApplication.shared.activationPolicy() == .accessory || NSApplication.shared.setActivationPolicy(.accessory)
guard isAccessory else { fatalError("macOS refused to run TakeOff as an accessory app") }
NSApplication.shared.delegate = applicationDelegate
NSApplication.shared.run()
