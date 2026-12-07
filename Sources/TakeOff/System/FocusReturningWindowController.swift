import AppKit

/// Base for a single window that activates TakeOff when shown and hands focus back when closed.
/// Template Method: subclasses supply the title and content, and may hook into showing and closing.
/// The window is built on each show and released after it closes, so its views and layers don't stay in memory.
/// State a subclass keeps in the controller or its model (such as Settings' `SmallIconStore`) does stay.
@MainActor
class FocusReturningWindowController: NSObject, NSWindowDelegate {
    private let problems: ProblemReporter
    private var window: NSWindow?
    // TODO: each window remembers its own previous app, so closing Settings while About is open sends focus to
    // Settings' app and drops About behind it. Harmless; not fixed.
    /// The app the user came from, which gets focus back on close, if known.
    private(set) var previousApplication: NSRunningApplication?
    private var originalCollectionBehavior: NSWindow.CollectionBehavior?

    /// Floats above the launcher, including over full-screen apps.
    var isFloatingAboveLauncher = false {
        didSet {
            // `makeWindow` applies the state to a window made later.
            guard let window else { return }
            applyFloatingState(to: window)
        }
    }

    /// Whether closing hands focus back. Set false when someone else does it.
    var isHandingFocusBackOnClose = true

    /// Called on close with the app the user came from, if known.
    var onClose: ((_ previousApplication: NSRunningApplication?) -> Void)?

    /// Whether the window is on screen.
    var isVisible: Bool { window?.isVisible == true }

    /// Closes the window if it's open.
    func close() {
        guard isVisible else { return }
        window?.close()
    }

    /// The window is created on show.
    init(problems: ProblemReporter) {
        self.problems = problems
        super.init()
    }

    /// The title. Subclasses must override.
    var windowTitle: String {
        fatalError("Subclasses must override windowTitle")
    }

    /// The content, made for each new window. Subclasses must override.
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
        let window = window ?? makeWindow()
        if !window.isVisible {
            prepareToAppear()
            guard placeAtCenterOfPointerScreen(window) else { return }
        }
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
        // macOS may refuse `activate()` (seen from a menu bar menu action while the menu closes), which would leave
        // the window behind the front app. Keep it in front regardless, and ask again once the menu has gone.
        window.orderFrontRegardless()
        DeferredWork.performLater { [weak self] in self?.activateIfStillShown() }
    }

    /// Shows the window in place of another that is closing, taking over the app focus goes back to.
    /// The app is kept only if the window appeared.
    func show(handingFocusBackTo application: NSRunningApplication?) {
        show()
        guard isVisible, let application else { return }
        previousApplication = application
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
        // Released once the close has finished; a show in the meantime keeps it.
        DeferredWork.performLater { [weak self] in self?.releaseClosedWindow() }
    }

    // One level above the launcher.
    private static let levelAboveLauncher = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

    private func activateIfStillShown() {
        guard let window, window.isVisible, !NSApplication.shared.isActive else { return }
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func releaseClosedWindow() {
        guard let window, !window.isVisible else { return }
        window.delegate = nil
        self.window = nil
        originalCollectionBehavior = nil
    }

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
    private func placeAtCenterOfPointerScreen(_ window: NSWindow) -> Bool {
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
        // This controller owns the window and releases it in `releaseClosedWindow`.
        window.isReleasedWhenClosed = false
        self.window = window
        applyFloatingState(to: window)
        window.delegate = self
        return window
    }
}
