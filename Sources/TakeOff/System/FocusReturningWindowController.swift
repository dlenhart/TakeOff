import AppKit

/// Base for a single-instance window that activates TakeOff when shown and returns focus to the app the user came
/// from when closed.
///
/// Template Method: subclasses supply the title and content, and may hook into showing and closing.
@MainActor
class FocusReturningWindowController: NSObject, NSWindowDelegate {
    private let problems: ProblemReporter
    private var isWindowMade = false
    private lazy var window = makeWindow()
    // TODO: Settings and About each remember their own previous app; closing Settings while About is open hands
    // focus to Settings' app and drops About behind it (final review, 2026-12-05). Harmless; not fixed.
    private var previousApplication: NSRunningApplication?
    private var originalCollectionBehavior: NSWindow.CollectionBehavior?

    /// Whether the window sits above the launcher (status bar level) and may appear over full-screen apps.
    var isFloatingAboveLauncher = false {
        didSet {
            // Reading `window` would make it; a window not yet made picks the state up in `makeWindow`.
            guard isWindowMade else { return }
            applyFloatingState(to: window)
        }
    }

    /// Whether closing returns focus to the app the user came from. An owner that takes focus elsewhere sets false.
    var handsFocusBackOnClose = true

    /// Called from `windowWillClose` after `prepareToClose()`, with the app the user came from, if known.
    var onClose: ((_ previousApplication: NSRunningApplication?) -> Void)?

    /// Whether the window is on screen.
    var isVisible: Bool { isWindowMade && window.isVisible }

    /// Closes the window if it is visible.
    func close() {
        // Not `window.isVisible`: reading `window` would make a window nobody asked for.
        guard isVisible else { return }
        window.close()
    }

    /// Creates the controller; the window itself is made when first shown. `problems` hears of a failure to place it.
    init(problems: ProblemReporter) {
        self.problems = problems
        super.init()
    }

    /// The window's title. Subclasses must override.
    var windowTitle: String {
        fatalError("Subclasses must override windowTitle")
    }

    /// The window's content. Subclasses must override; called once, when the window is first made.
    func makeContentViewController() -> NSViewController {
        fatalError("Subclasses must override makeContentViewController()")
    }

    /// Called by `show()` only when the window is not already visible, before it is centred. Does nothing by default.
    func prepareToAppear() {}

    /// Called when the window closes, before focus is handed back. Does nothing by default.
    func prepareToClose() {}

    /// Brings the window forward; an already open window is reused, never duplicated, and keeps its place.
    func show() {
        let frontmostApplication = NSWorkspace.shared.frontmostApplication
        if let frontmostApplication, frontmostApplication != NSRunningApplication.current {
            previousApplication = frontmostApplication
        }
        if !window.isVisible {
            prepareToAppear()
            guard placeAtCenterOfPointerScreen() else { return }
        }
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Runs the subclass's close hook, then tells `onClose` which app the user came from, then gives focus back to
    /// that app unless `handsFocusBackOnClose` was false when closing began (`onClose` may reset it).
    func windowWillClose(_ notification: Notification) {
        prepareToClose()
        // Read before `onClose`, whose owner may reset the flag for the next opening.
        let shouldHandFocusBack = handsFocusBackOnClose
        onClose?(previousApplication)
        if shouldHandFocusBack {
            FocusHandback.handFocusBack(to: previousApplication)
        }
        previousApplication = nil
    }

    /// One level above the launcher's `.statusBar`, so the window is never hidden behind it.
    private static let levelAboveLauncher = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

    /// Applies `isFloatingAboveLauncher` to the window; its own collection behavior is remembered when it first
    /// floats so that it can be restored exactly.
    private func applyFloatingState(to window: NSWindow) {
        if isFloatingAboveLauncher {
            if originalCollectionBehavior == nil { originalCollectionBehavior = window.collectionBehavior }
            window.level = Self.levelAboveLauncher
            window.collectionBehavior.formUnion([.fullScreenAuxiliary, .moveToActiveSpace])
            return
        }
        window.level = .normal
        if let originalCollectionBehavior { window.collectionBehavior = originalCollectionBehavior }
        originalCollectionBehavior = nil
    }

    /// Sizes the window to its content and centers it on the display holding the pointer, as the launcher does;
    /// false, after reporting it, when there is no display.
    ///
    /// `NSWindow.center()` is not used: it places windows in the upper third. The size is taken from the content's
    /// fitting size because SwiftUI may not yet have resized the window for state changed in `prepareToAppear()`.
    private func placeAtCenterOfPointerScreen() -> Bool {
        let screens = NSScreen.screens
        guard let screenIndex = ScreenSelection.index(of: NSEvent.mouseLocation, inFrames: screens.map(\.frame)) else {
            problems.report(.internalFault, message: "TakeOff found no display to show \(windowTitle) on. Connect a display and try again.", isAlert: true)
            return false
        }
        if let contentView = window.contentViewController?.view {
            contentView.layoutSubtreeIfNeeded()
            window.setContentSize(contentView.fittingSize)
        }
        window.layoutIfNeeded()
        window.setFrameOrigin(WindowPlacement.centeredOrigin(of: window.frame.size, in: screens[screenIndex].frame))
        return true
    }

    private func makeWindow() -> NSWindow {
        let window = ClosableWindow(contentViewController: makeContentViewController())
        window.styleMask = [.titled, .closable]
        window.title = windowTitle
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = TakeOffColors.windowBackground
        window.isReleasedWhenClosed = false
        isWindowMade = true
        applyFloatingState(to: window)
        window.delegate = self
        return window
    }
}
