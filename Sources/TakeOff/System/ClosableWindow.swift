import AppKit

/// Closes with Command-W, which an accessory app without a main menu does not get on its own.
final class ClosableWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The first responder, such as the Settings shortcut recorder, sees the keys first, so Command-W can be recorded.
        if super.performKeyEquivalent(with: event) { return true }
        let isCommandW = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
            && event.charactersIgnoringModifiers == "w"
        guard isCommandW else { return false }
        performClose(nil)
        return true
    }
}
