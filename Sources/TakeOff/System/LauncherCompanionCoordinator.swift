import AppKit

/// The launcher as the coordinator needs it: open or not, holdable open, and able to take typing again.
@MainActor
protocol HoldableLauncher: AnyObject {
    /// Whether the launcher is on screen (the presenter's state).
    var isOpen: Bool { get }
    /// Whether losing key status must not dismiss the launcher (the panel's state).
    var isHeldOpen: Bool { get set }
    /// Makes the launcher key again with the cursor in its search field.
    func takeTypingAgain()
}

/// A window that can be held over the launcher (Settings, Help), as the coordinator needs it.
@MainActor
protocol LauncherCompanionWindow: AnyObject {
    /// Whether the window is on screen.
    var isVisible: Bool { get }
    /// Whether the window is capturing a new shortcut.
    var isRecording: Bool { get }
    /// Whether the window sits above the launcher.
    var isFloatingAboveLauncher: Bool { get set }
    /// Whether closing hands focus back by itself; false when the owner does it.
    var handsFocusBackOnClose: Bool { get set }
    /// Called as the window closes, with the app the user came from, if known.
    var onClose: ((NSRunningApplication?) -> Void)? { get set }
    /// Brings the window forward, reusing it when already open.
    func show()
    /// Closes the window if it is visible.
    func close()
}

extension SettingsWindow: LauncherCompanionWindow {}
extension HelpWindow: LauncherCompanionWindow {}

/// Adapter making the panel and the presenter, which each own half of the launcher's state, one `HoldableLauncher`.
@MainActor
final class HeldLauncher: HoldableLauncher {
    // Unowned: the composition root owns both and outlives this adapter.
    private unowned let panel: LauncherPanel
    private unowned let presenter: LauncherPresenter

    /// Creates the adapter over the panel (key status, holding) and the presenter (open state); neither is retained.
    init(panel: LauncherPanel, presenter: LauncherPresenter) {
        self.panel = panel
        self.presenter = presenter
    }

    /// Whether the presenter has the launcher open.
    var isOpen: Bool { presenter.isOpen }

    /// Whether the panel ignores losing key status; reads and writes the panel's flag.
    var isHeldOpen: Bool {
        get { panel.isHeldOpen }
        set { panel.isHeldOpen = newValue }
    }

    /// Makes the panel key again with the cursor in its search field.
    func takeTypingAgain() { panel.takeTypingAgain() }
}

/// Gives focus back to an app and calls `then` once TakeOff has stepped down; returns a cancel for a `then` not yet called.
typealias FocusHandbackAwaitingDeactivation = @MainActor (NSRunningApplication?, _ then: @escaping @MainActor () -> Void) -> @MainActor () -> Void

/// Keeps the launcher open behind the companion windows (Settings, Help) opened from its buttons, and restores the
/// launcher when the last of them closes.
///
/// Mediator between the launcher and its companion windows, which know nothing of each other.
@MainActor
final class LauncherCompanionCoordinator {
    private let launcher: HoldableLauncher
    private let windows: [LauncherCompanionWindow]
    private let handFocusBack: FocusHandbackAwaitingDeactivation
    /// The companions opened from the launcher that have not closed since; survives the launcher closing so an
    /// outside click (which closes the launcher first) still takes them with it.
    private var windowsOpenedFromLauncher: Set<ObjectIdentifier> = []
    /// The companions the launcher's last closing took along (open from the launcher and visible); read by the
    /// outside-click report that follows that closing.
    private var windowsClosingWithLauncher: [LauncherCompanionWindow] = []
    /// The app the user came from, remembered when a companion closes while another is still open: a window opened
    /// second, while TakeOff was already active, recorded no app, so the last to close may know none.
    private var savedPreviousApplication: NSRunningApplication?
    private var cancelPendingRefocus: (@MainActor () -> Void)?
    /// The app a pending refocus is handing focus back to; kept so cancelling the refocus does not lose it.
    private var pendingRefocusApplication: NSRunningApplication?

    /// `handFocusBack` gives focus back to the app, and calls `then` once TakeOff is no longer active; it returns a
    /// function that cancels a `then` not yet called.
    init(
        launcher: HoldableLauncher,
        windows: [LauncherCompanionWindow],
        handFocusBack: @escaping FocusHandbackAwaitingDeactivation
    ) {
        self.launcher = launcher
        self.windows = windows
        self.handFocusBack = handFocusBack
        for window in windows {
            window.onClose = { [weak self, weak window] previousApplication in
                guard let self, let window else { return }
                companionDidClose(window, previousApplication: previousApplication)
            }
        }
    }

    /// Whether a shortcut press must be ignored: a companion is capturing a new shortcut and the press is its input.
    var shouldIgnoreShortcut: Bool { windows.contains { $0.isVisible && $0.isRecording } }

    /// A launcher button was clicked: the window floats above the launcher, which stays open behind it.
    func openFromLauncher(_ window: LauncherCompanionWindow) {
        precondition(windows.contains { $0 === window }, "opened a window the coordinator does not manage")
        // A hand-back still pending would take typing back while this window is open; the coordinator redoes it when
        // the last companion closes, so the app it was going to is kept for then (this window may record none).
        if cancelPendingRefocus != nil, let pendingRefocusApplication { savedPreviousApplication = pendingRefocusApplication }
        cancelPendingRefocus?()
        cancelPendingRefocus = nil
        pendingRefocusApplication = nil
        launcher.isHeldOpen = true
        windowsOpenedFromLauncher.insert(ObjectIdentifier(window))
        window.isFloatingAboveLauncher = true
        // The coordinator hands focus back itself, in order, once the launcher needs it afterwards.
        window.handsFocusBackOnClose = false
        window.show()
    }

    /// A window was opened from the menu: it floats above the launcher when that is held open behind another companion,
    /// or it would open hidden behind it. It is not tracked as launcher-opened, so closing it never ends the hold.
    func showFromMenu(_ window: LauncherCompanionWindow) {
        if launcher.isHeldOpen { window.isFloatingAboveLauncher = true }
        window.show()
    }

    /// The launcher closed for any reason; companions, if open, become ordinary windows.
    func launcherDidClose() {
        cancelPendingRefocus?()
        cancelPendingRefocus = nil
        pendingRefocusApplication = nil
        // Recorded before it is cleared: the presenter reports an outside click only after this call, and the
        // report must still know which companions this closing took along.
        windowsClosingWithLauncher = windows.filter { windowsOpenedFromLauncher.contains(ObjectIdentifier($0)) && $0.isVisible }
        windowsOpenedFromLauncher.removeAll()
        savedPreviousApplication = nil
        launcher.isHeldOpen = false
        // Unguarded: resetting a hidden window is harmless, and it unsticks state if `show()` bailed for no display.
        windows.forEach(resetToOrdinaryWindow)
    }

    /// The launcher closed because of a click outside it; companions floating above it go too.
    func launcherClosedByOutsideClick() {
        // The presenter calls this right after `launcherDidClose`, so the record is good for this one call only.
        let windowsToClose = windowsClosingWithLauncher
        windowsClosingWithLauncher = []
        for window in windowsToClose where window.isVisible {
            // The user just clicked another app, which must stay frontmost, so closing must not hand focus back.
            // `launcherDidClose` already emptied the opened-from-launcher set, so `companionDidClose` does nothing more.
            window.handsFocusBackOnClose = false
            window.close()
            // `close()` may not reach `companionDidClose` (nothing visible to close); never leave the flag unset.
            window.handsFocusBackOnClose = true
        }
    }

    private func resetToOrdinaryWindow(_ window: LauncherCompanionWindow) {
        window.isFloatingAboveLauncher = false
        window.handsFocusBackOnClose = true
    }

    private func companionDidClose(_ window: LauncherCompanionWindow, previousApplication: NSRunningApplication?) {
        let wasOpenedFromLauncher = windowsOpenedFromLauncher.remove(ObjectIdentifier(window)) != nil
        resetToOrdinaryWindow(window)
        // Not opened from the launcher (or the launcher closed since): the window hands focus back itself, being
        // the single owner of that.
        guard wasOpenedFromLauncher else { return }
        if !windowsOpenedFromLauncher.isEmpty {
            // Another companion still needs the launcher held; the last one to close hands focus back.
            if let previousApplication { savedPreviousApplication = previousApplication }
            return
        }
        let applicationToHandBackTo = previousApplication ?? savedPreviousApplication
        savedPreviousApplication = nil
        guard launcher.isHeldOpen && launcher.isOpen else { return }
        // Still held until TakeOff has stepped down: releasing it earlier lets that deactivation dismiss the launcher,
        // and key status taken before it would be taken away again.
        pendingRefocusApplication = applicationToHandBackTo
        cancelPendingRefocus = handFocusBack(applicationToHandBackTo) { [weak self, launcher] in
            self?.cancelPendingRefocus = nil
            self?.pendingRefocusApplication = nil
            // The launcher may have closed while the hand-back was pending.
            guard launcher.isOpen else { return }
            launcher.isHeldOpen = false
            launcher.takeTypingAgain()
        }
    }

    /// The real hand-back: reactivates the app, then runs `then` once TakeOff itself has stopped being the active app.
    ///
    /// Waiting for the other app's activation is not enough: TakeOff's own deactivation arrives about 10 ms after it
    /// and takes key status from a launcher that has just been made key (seen in a log, 2026-12-06). After TakeOff
    /// steps down, the launcher takes key as on a normal summon, with the other app still frontmost.
    /// When TakeOff is not active, there is nobody to hand back to, or the activation is refused, `then` runs at
    /// once, so no observer is left waiting for a notification that may never come.
    static func handFocusBackAndAwaitDeactivation(
        _ application: NSRunningApplication?, then: @escaping @MainActor () -> Void
    ) -> @MainActor () -> Void {
        guard NSApplication.shared.isActive else {
            FocusHandback.handFocusBack(to: application)
            then()
            return {}
        }
        let observation = OneShotObservation()
        observation.token = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                observation.stop()
                then()
            }
        }
        guard FocusHandback.handFocusBack(to: application) else {
            observation.stop()
            then()
            return {}
        }
        return { observation.stop() }
    }
}

/// Holds a notification observer so its own callback can remove it after one use.
///
/// `@unchecked Sendable` because the observer closure must capture it, yet every access happens on the main queue
/// (the observer is registered with `queue: .main` and the callers are main-actor), so there is no data race.
private final class OneShotObservation: @unchecked Sendable {
    var token: NSObjectProtocol?

    func stop() {
        guard let token else { return }
        NotificationCenter.default.removeObserver(token)
        self.token = nil
    }
}
