import AppKit
import TakeOffCore

/// The view of the launcher: shows what the presenter says and reports what the user does.
@MainActor
final class LauncherPanel: NSObject {
    private let presenter: LauncherPresenter
    private let problems: ProblemReporter
    private let launcherContentView: LauncherContentView
    private let window: LauncherWindow
    private let scrollInput: ScrollInput

    /// Called when the user clicks the gear; the owner of the Settings window decides what happens.
    var onOpenSettings: (() -> Void)?

    /// Called when the user clicks the info button; the owner of the help window decides what happens.
    var onOpenHelp: (() -> Void)?

    /// While true, losing key status does not dismiss the launcher; it stays open behind a window that took focus.
    var isHeldOpen = false

    /// Creates the panel, not yet visible. Icons are asked for only when they are drawn.
    init(presenter: LauncherPresenter, icons: IconCache, problems: ProblemReporter) {
        self.presenter = presenter
        self.problems = problems
        launcherContentView = LauncherContentView(icons: icons)
        window = LauncherWindow(contentView: launcherContentView)
        scrollInput = ScrollInput(presenter: presenter, settleTimer: SettleTimer())
        super.init()
        connectInput()
        observeInterruptions()
    }

    // MARK: Showing

    /// Shows the panel on the screen holding the pointer, with an empty search field that takes typing at once.
    func show(_ content: LauncherContent) {
        let screens = NSScreen.screens
        guard let screenIndex = ScreenSelection.index(of: NSEvent.mouseLocation, inFrames: screens.map(\.frame)) else {
            problems.report(.internalFault, message: "TakeOff found no display to appear on. Connect a display and try again.", isAlert: true)
            presenter.dismiss()
            return
        }
        let screenFrame = screens[screenIndex].frame
        let size = LauncherContentView.panelSize
        window.setFrameOrigin(NSPoint(x: screenFrame.midX - size.width / 2, y: screenFrame.midY - size.height / 2))
        launcherContentView.clearSearchText()
        launcherContentView.show(content, isAnimated: false)
        takeTypingAgain()
    }

    /// Makes the panel key again with the cursor in the search field; reports a fault if the field refuses typing.
    func takeTypingAgain() {
        window.makeKeyAndOrderFront(nil)
        if window.makeFirstResponder(launcherContentView.searchField) { return }
        problems.report(.internalFault, message: "TakeOff's search field could not take typing. Reopen TakeOff.", isAlert: true)
    }

    /// Shows new content in the open panel.
    func update(_ content: LauncherContent, isAnimated: Bool) {
        launcherContentView.show(content, isAnimated: isAnimated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    /// Hides the panel at once, then lets go of everything that could draw or fire while hidden.
    func hide() {
        window.orderOut(nil)
        scrollInput.reset()
        launcherContentView.carousel.clear()
        // Ends editing, so unfinished input method text cannot reappear in the next summon.
        window.makeFirstResponder(nil)
        launcherContentView.clearSearchText()
    }

    /// Replaces the picture of one icon, if it is drawn.
    func redrawIcon(for identity: ApplicationIdentity) {
        launcherContentView.carousel.redrawIcon(for: identity)
    }

    // MARK: Input

    private func connectInput() {
        launcherContentView.searchField.delegate = self
        launcherContentView.carousel.onOpen = { [weak self] in self?.presenter.open($0) }
        window.delegate = self
        window.onCancel = { [weak self] in self?.presenter.cancel() }
        launcherContentView.onClearButton = { [weak self] in self?.presenter.clearQuery() }
        launcherContentView.onSettingsButton = { [weak self] in self?.onOpenSettings?() }
        launcherContentView.onInfoButton = { [weak self] in self?.onOpenHelp?() }
        presenter.onQueryCleared = { [weak self] in self?.launcherContentView.clearSearchText() }
        window.onScroll = { [weak self] in self?.scrollInput.handle(ScrollSample($0)) }
    }

    private func observeInterruptions() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(dismissAfterInterruption), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(dismissAfterInterruption), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func dismissAfterInterruption() {
        presenter.dismiss()
    }

    private func perform(_ command: LauncherKeyCommand) {
        switch command {
        case .step(let direction): presenter.step(direction)
        case .openSelected: presenter.openSelected()
        case .dismiss: presenter.cancel()
        }
    }
}

extension LauncherPanel: NSTextFieldDelegate {
    /// Reads the editor rather than the field, whose value would end an input method's composition.
    func controlTextDidChange(_ notification: Notification) {
        guard let editor = launcherContentView.searchField.currentEditor() else { return }
        launcherContentView.showClearButton(isTextPresent: !editor.string.isEmpty)
        // The commit of an input method's composition posts another change, which filters then.
        guard (editor as? NSTextView)?.hasMarkedText() != true else { return }
        presenter.updateQuery(editor.string)
    }

    /// Lets the launcher's keys through only after an input method that is composing has had its turn.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard let command = LauncherKeyCommand(selector) else { return false }
        perform(command)
        return true
    }
}

extension LauncherPanel: NSWindowDelegate {
    /// Losing key status closes the launcher, whatever took it, unless it is held open.
    func windowDidResignKey(_ notification: Notification) {
        guard !isHeldOpen else { return }
        presenter.dismiss()
    }
}
