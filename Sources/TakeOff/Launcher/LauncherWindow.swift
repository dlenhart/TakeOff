import AppKit

/// A borderless window that takes typing without activating TakeOff, so the previous app keeps its place.
@MainActor
final class LauncherWindow: NSPanel {
    /// Called when Esc reaches the window itself rather than the search field.
    var onCancel: (() -> Void)?
    /// Called with every scroll event over the window, the search field included.
    var onScroll: ((NSEvent) -> Void)?

    /// Creates the window, not yet visible.
    init(contentView: NSView) {
        super.init(
            contentRect: NSRect(origin: .zero, size: contentView.frame.size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        self.contentView = contentView
        level = .statusBar
        // The colors are fixed and dark; the insertion point must be drawn for them.
        appearance = NSAppearance(named: .darkAqua)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        // Hover highlights need mouse-moved events even though the panel never becomes the active window's main.
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
    }

    /// Needed for the search field to take typing, which a borderless panel refuses by default.
    override var canBecomeKey: Bool { true }
    /// The launcher never becomes the main window of the application.
    override var canBecomeMain: Bool { false }

    /// Escape while no text editing command claims it.
    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    /// Taken here because the search field's editor would otherwise swallow scrolling over it.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .scrollWheel else {
            super.sendEvent(event)
            return
        }
        onScroll?(event)
    }
}
