import AppKit

/// Gives focus back to the app the user was in after TakeOff took it for an alert or the settings window (R42).
@MainActor
enum FocusHandback {
    /// Reactivates `previousApplication`, the app that was frontmost before TakeOff took focus.
    ///
    /// Does nothing when there was no such app or it was TakeOff itself.
    /// Returns false when nothing was activated: no such app, TakeOff itself, or a refused activation.
    @discardableResult
    static func handFocusBack(to previousApplication: NSRunningApplication?) -> Bool {
        guard let previousApplication, previousApplication != NSRunningApplication.current else { return false }
        // TODO: a refused activation is not reported to the user; callers that wait for activation proceed at once.
        return previousApplication.activate()
    }
}
