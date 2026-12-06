import AppKit

/// Base for a single window that activates TakeOff when shown and hands focus back when closed.
/// Template Method: subclasses supply the title and content, and may hook into showing and closing.
@MainActor
class FocusReturningWindowController: NSObject, NSWindowDelegate {
    private let problems: ProblemReporter
    private var isWindowMade = false
    private lazy var window = makeWindow()
    // TODO: each window remembers its own previous app, so closing Settings while About is open sends focus to
    // Settings' app and drops About behind it. Harmless; not fixed.
    private var previousApplication: NSRunningApplication?
    private var originalCollectionBehavior: NSWindow.CollectionBehavior?

    /// Floats above the launcher, including over full-screen apps.
    var isFloatingAboveLauncher = false {
        didSet {
            // Don't touch `window` before it exists; `makeWindow` applies the state.
            guard isWindowMade else { return }
            applyFloatingState(to: window)
        }
    }

    /// Whether closing hands focus back. Set false when someone else does it.
    var isHandingFocusBackOnClose = true

    /// Called on close with the app the user came from, if known.
    var onClose: ((_ previousApplication: NSRunningApplication?) -> Void)?

    /// Whether the window is on screen.
    var isVisible: Bool { isWindowMade && window.isVisible }

    /// Closes the window if it's open.
    func close() {
        // Not `window.isVisible`, which would create the window.
        guard isVisible else { return }
        window.close()
    }

    /// The window is created on first show.
    init(problems: ProblemReporter) {
        self.problems = problems
        super.init()
    }

    /// The title. Subclasses must override.
    var windowTitle: String {
        fatalError("Subclasses must override windowTitle")
    }

    /// The content, made once. Subclasses must override.
    func makeContentViewController() -> NSViewController {
        fatalError("Subclasses must override makeContentViewController()")
    }

    /// Hook: called before a hidden window is shown.
    func prepareToAppear() {}

    /// Hook: called on close, before focus is handed back.
    func prepareToClose() {}

    /// Brings the window forward. An open window keeps its place.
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

    /// Runs the close hook, calls `onClose`, then hands focus back if `isHandingFocusBackOnClose` was set.
    func windowWillClose(_ notification: Notification) {
        prepareToClose()
        // Read first, since `onClose` may reset it.
        let isHandingFocusBack = isHandingFocusBackOnClose
        onClose?(previousApplication)
        if isHandingFocusBack {
            FocusHandback.handFocusBack(to: previousApplication)
        }
        previousApplication = nil
    }

    // One level above the launcher.
    private static let levelAboveLauncher = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

    // Remembers the original collection behaviour so it can be restored exactly.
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

    // Centres on the pointer's screen; false (after reporting) with no screen. Not `center()`, which sits high.
    // Uses the content's fitting size since SwiftUI may not have resized yet for `prepareToAppear()` changes.
    private func placeAtCenterOfPointerScreen() -> Bool {
        guard let screenFrame = WindowPlacement.pointerScreenFrame() else {
            problems.report(.internalFault, message: UserText.Windows.noDisplay(for: windowTitle), isAlert: true)
            return false
        }
        if let contentView = window.contentViewController?.view {
            contentView.layoutSubtreeIfNeeded()
            window.setContentSize(contentView.fittingSize)
        }
        window.layoutIfNeeded()
        window.setFrameOrigin(WindowPlacement.centeredOrigin(of: window.frame.size, in: screenFrame))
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
