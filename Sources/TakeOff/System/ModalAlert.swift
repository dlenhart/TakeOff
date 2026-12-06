import AppKit

/// Shows messages the user must see, one at a time.
@MainActor
enum ModalAlert {
    /// Shows `message` once the current work has returned.
    ///
    /// Reports come from main-actor tasks, and an alert running inside one would hold up every other task until
    /// it is closed. Deferred work runs outside any task, and waits while an earlier alert is open.
    static func present(_ message: String) {
        DeferredWork.performLater { show(message) }
    }

    /// Activates TakeOff and brings the open alert to the front; returns false when no alert is open.
    static func bringOpenAlertForward() -> Bool {
        // Alerts are TakeOff's only modal windows, so a modal window is always one of them.
        guard let alertWindow = NSApplication.shared.modalWindow else { return false }
        NSApplication.shared.activate()
        alertWindow.makeKeyAndOrderFront(nil)
        return true
    }

    /// Shows `heading` and `message` at once and returns when the user closes the alert, for a TakeOff about to quit.
    ///
    /// Focus is not handed back: once TakeOff has quit, macOS activates the next application itself.
    static func showBeforeQuitting(heading: String, message: String) {
        let alert = makeAlert(heading: heading, message: message)
        NSApplication.shared.activate()
        alert.runModal()
    }

    private static func show(_ message: String) {
        let alert = makeAlert(heading: "TakeOff", message: message)
        // TakeOff is an accessory app, so the alert's activation takes focus from whatever the user was using.
        let previousApplication = NSWorkspace.shared.frontmostApplication
        NSApplication.shared.activate()
        alert.runModal()
        FocusHandback.handFocusBack(to: previousApplication)
    }

    private static func makeAlert(heading: String, message: String) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = heading
        alert.informativeText = message
        return alert
    }
}
