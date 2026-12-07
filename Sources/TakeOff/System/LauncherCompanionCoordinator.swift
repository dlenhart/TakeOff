import AppKit

/// Mediator between the launcher and the windows opened from it (Settings, Help, and About from Help): keeps the
/// launcher open behind them and gives it focus back when the last one closes.
@MainActor
final class LauncherCompanionCoordinator {
    private let launcher: HoldableLauncher
    private let windows: [LauncherCompanionWindow]
    private let handFocusBack: FocusHandbackAwaitingDeactivation
    /// Windows opened from the launcher and still open.
    private var windowsOpenedFromLauncher: Set<ObjectIdentifier> = []
    /// Windows open when the launcher last closed; read by the outside-click call that follows.
    private var windowsClosingWithLauncher: [LauncherCompanionWindow] = []
    /// The app the user came from, kept when one window closes while another is open. The second window opened
    /// while TakeOff was already active, so it never saw that app.
    private var savedPreviousApplication: NSRunningApplication?
    private var cancelPendingRefocus: (@MainActor () -> Void)?
    /// Where a pending refocus is going, kept in case it's cancelled.
    private var pendingRefocusApplication: NSRunningApplication?

    /// `handFocusBack` hands focus back and calls `then` once TakeOff is inactive, returning a cancel function.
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

    /// True while a window is recording a shortcut, so the press is input, not a toggle.
    var isShortcutIgnored: Bool { windows.contains { $0.isVisible && $0.isRecording } }

    /// A launcher button was clicked: show the window above the launcher and keep the launcher open.
    func openFromLauncher(_ window: LauncherCompanionWindow) {
        precondition(windows.contains { $0 === window }, "opened a window the coordinator does not manage")
        // Cancel a pending refocus (it would steal focus from this window), but keep its target app for later.
        if cancelPendingRefocus != nil, let pendingRefocusApplication { savedPreviousApplication = pendingRefocusApplication }
        cancelPendingRefocus?()
        forgetPendingRefocus()
        launcher.isHeldOpen = true
        windowsOpenedFromLauncher.insert(ObjectIdentifier(window))
        window.isFloatingAboveLauncher = true
        // The coordinator hands focus back itself when the last window closes.
        window.isHandingFocusBackOnClose = false
        window.show()
    }

    /// Opened from the menu: floats above a held launcher so it isn't hidden, but doesn't join the hold.
    func showFromMenu(_ window: LauncherCompanionWindow) {
        if launcher.isHeldOpen { window.isFloatingAboveLauncher = true }
        window.show()
    }

    /// Swaps one window for another (How to Use's About button). From the launcher, the new window joins the hold
    /// before the old one closes, so the launcher never sees zero windows. From the menu, the new window takes over
    /// handing focus back to the app the user came from. If the new window can't appear, the old one stays open.
    func replace(_ closingWindow: LauncherCompanionWindow, with openingWindow: LauncherCompanionWindow) {
        if isHeldForLauncher(closingWindow) {
            replaceHeldWindow(closingWindow, with: openingWindow)
            return
        }
        showInPlaceOfMenuWindow(openingWindow, closingWindow: closingWindow)
        guard openingWindow.isVisible else { return }
        // The opening window hands focus back now.
        closingWindow.isHandingFocusBackOnClose = false
        closingWindow.close()
        closingWindow.isHandingFocusBackOnClose = true
    }

    private func isHeldForLauncher(_ window: LauncherCompanionWindow) -> Bool {
        windowsOpenedFromLauncher.contains(ObjectIdentifier(window))
    }

    private func replaceHeldWindow(_ closingWindow: LauncherCompanionWindow, with openingWindow: LauncherCompanionWindow) {
        openFromLauncher(openingWindow)
        guard openingWindow.isVisible else {
            // It never appeared, so it must not keep the launcher held; the closing window still does.
            windowsOpenedFromLauncher.remove(ObjectIdentifier(openingWindow))
            resetToOrdinaryWindow(openingWindow)
            return
        }
        closingWindow.close()
    }

    private func showInPlaceOfMenuWindow(_ openingWindow: LauncherCompanionWindow, closingWindow: LauncherCompanionWindow) {
        // Already held for the launcher: the coordinator hands focus back, so leave its app alone.
        if isHeldForLauncher(openingWindow) {
            openingWindow.show()
            return
        }
        if launcher.isHeldOpen { openingWindow.isFloatingAboveLauncher = true }
        openingWindow.show(handingFocusBackTo: closingWindow.previousApplication)
    }

    /// The launcher closed; any open windows become ordinary.
    func launcherDidClose() {
        cancelPendingRefocus?()
        forgetPendingRefocus()
        // Recorded for `launcherClosedByOutsideClick`, which the presenter calls next.
        windowsClosingWithLauncher = windows.filter { windowsOpenedFromLauncher.contains(ObjectIdentifier($0)) && $0.isVisible }
        windowsOpenedFromLauncher.removeAll()
        savedPreviousApplication = nil
        launcher.isHeldOpen = false
        // Reset every window; harmless if hidden, and clears state if `show()` bailed.
        windows.forEach(resetToOrdinaryWindow)
    }

    /// A click outside closed the launcher; close the windows that were with it.
    func launcherClosedByOutsideClick() {
        // Valid only right after `launcherDidClose`.
        let windowsToClose = windowsClosingWithLauncher
        windowsClosingWithLauncher = []
        for window in windowsToClose where window.isVisible {
            // The clicked app must stay in front, so don't hand focus back.
            window.isHandingFocusBackOnClose = false
            window.close()
            // Restore the flag even if `close()` did nothing.
            window.isHandingFocusBackOnClose = true
        }
    }

    private func resetToOrdinaryWindow(_ window: LauncherCompanionWindow) {
        window.isFloatingAboveLauncher = false
        window.isHandingFocusBackOnClose = true
    }

    private func companionDidClose(_ window: LauncherCompanionWindow, previousApplication: NSRunningApplication?) {
        let wasOpenedFromLauncher = windowsOpenedFromLauncher.remove(ObjectIdentifier(window)) != nil
        resetToOrdinaryWindow(window)
        // Not ours (or the launcher has closed): the window hands focus back itself.
        guard wasOpenedFromLauncher else { return }
        if !windowsOpenedFromLauncher.isEmpty {
            // Another window is still open; the last one hands focus back.
            if let previousApplication { savedPreviousApplication = previousApplication }
            return
        }
        let applicationToHandBackTo = previousApplication ?? savedPreviousApplication
        savedPreviousApplication = nil
        guard launcher.isHeldOpen && launcher.isOpen else { return }
        handFocusBackThenRestoreLauncher(to: applicationToHandBackTo)
    }

    /// Stays held until TakeOff deactivates, or the deactivation would dismiss the launcher and steal its focus.
    private func handFocusBackThenRestoreLauncher(to application: NSRunningApplication?) {
        pendingRefocusApplication = application
        cancelPendingRefocus = handFocusBack(application) { [weak self, launcher] in
            self?.forgetPendingRefocus()
            // The launcher may have closed meanwhile.
            guard launcher.isOpen else { return }
            launcher.isHeldOpen = false
            launcher.takeTypingAgain()
        }
    }

    private func forgetPendingRefocus() {
        cancelPendingRefocus = nil
        pendingRefocusApplication = nil
    }
}
