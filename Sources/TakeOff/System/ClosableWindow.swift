import AppKit

/// Adds Cmd-W, which an app with no main menu doesn't get for free.
final class ClosableWindow: NSWindow {
    private static let closeKey = "w"

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // The first responder goes first, so the shortcut recorder can still record Cmd-W.
        if super.performKeyEquivalent(with: event) { return true }
        let isCommandW = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
            && event.charactersIgnoringModifiers == Self.closeKey
        guard isCommandW else { return false }
        performClose(nil)
        return true
    }
}
