import AppKit

/// A borderless panel that takes typing without activating TakeOff, so the previous app stays frontmost.
@MainActor
final class LauncherWindow: NSPanel {
    /// Called when Esc reaches the window rather than the field.
    var onCancel: (() -> Void)?
    /// Called with every scroll event, including over the field.
    var onScroll: ((NSEvent) -> Void)?

    /// Creates the window, hidden.
    init(contentView: NSView) {
        super.init(
            contentRect: NSRect(origin: .zero, size: contentView.frame.size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        self.contentView = contentView
        level = .statusBar
        // Dark so the text cursor shows against our fixed dark colours.
        appearance = NSAppearance(named: .darkAqua)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        // Hover highlights need mouse-moved events.
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
    }

    /// Borderless panels refuse typing by default.
    override var canBecomeKey: Bool { true }
    /// Never the main window.
    override var canBecomeMain: Bool { false }

    /// Esc that no editing command claimed.
    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    /// Intercepts scrolling, which the search field would otherwise swallow.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .scrollWheel else {
            super.sendEvent(event)
            return
        }
        onScroll?(event)
    }
}
