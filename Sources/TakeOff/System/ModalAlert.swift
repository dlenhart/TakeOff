import AppKit

/// Alerts the user must see, one at a time.
@MainActor
enum ModalAlert {
    /// Shows `message` after the current work. Running it inside a task would block other tasks until it closed.
    static func present(_ message: String) {
        DeferredWork.performLater { show(message) }
    }

    /// Brings an open alert to the front; false if none.
    static func bringOpenAlertForward() -> Bool {
        // Alerts are TakeOff's only modal windows.
        guard let alertWindow = NSApplication.shared.modalWindow else { return false }
        NSApplication.shared.activate()
        alertWindow.makeKeyAndOrderFront(nil)
        return true
    }

    /// Shows an alert right away and waits, for when TakeOff is about to quit (macOS restores focus after).
    static func showBeforeQuitting(heading: String, message: String) {
        let alert = makeAlert(heading: heading, message: message)
        NSApplication.shared.activate()
        alert.runModal()
    }

    private static func show(_ message: String) {
        let alert = makeAlert(heading: UserText.Alerts.heading, message: message)
        // The alert takes focus, so give it back afterwards.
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
