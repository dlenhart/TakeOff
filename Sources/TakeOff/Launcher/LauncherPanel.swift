import AppKit
import TakeOffCore

/// The launcher's view: shows what the presenter says and reports what the user does.
@MainActor
final class LauncherPanel: NSObject {
    private let presenter: LauncherPresenter
    private let problems: ProblemReporter
    private let launcherContentView: LauncherContentView
    private let window: LauncherWindow
    private let scrollInput: ScrollInput

    /// Called when the gear is clicked.
    var onOpenSettings: (() -> Void)?

    /// Called when the info button is clicked.
    var onOpenHelp: (() -> Void)?

    /// While true, losing focus doesn't dismiss the launcher (it stays behind Settings or Help).
    var isHeldOpen = false

    /// Creates the panel, hidden.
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

    /// Shows the panel on the pointer's screen, ready for typing.
    func show(_ content: LauncherContent) {
        guard let screenFrame = WindowPlacement.pointerScreenFrame() else {
            problems.report(.internalFault, message: UserText.Launcher.noDisplay, isAlert: true)
            presenter.dismiss()
            return
        }
        window.setFrameOrigin(WindowPlacement.centeredOrigin(of: LauncherLayout.panelSize, in: screenFrame))
        launcherContentView.clearSearchText()
        launcherContentView.show(content, isAnimated: false)
        takeTypingAgain()
    }

    /// Puts focus back in the search field.
    func takeTypingAgain() {
        window.makeKeyAndOrderFront(nil)
        if window.makeFirstResponder(launcherContentView.searchField) { return }
        problems.report(.internalFault, message: UserText.Launcher.searchFieldRefusedTyping, isAlert: true)
    }

    /// Updates the open panel.
    func update(_ content: LauncherContent, isAnimated: Bool) {
        launcherContentView.show(content, isAnimated: isAnimated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    /// Hides at once and releases anything that could draw or fire while hidden.
    func hide() {
        window.orderOut(nil)
        scrollInput.reset()
        launcherContentView.carousel.clear()
        // End editing so half-typed input method text doesn't come back next time.
        window.makeFirstResponder(nil)
        launcherContentView.clearSearchText()
    }

    /// Refreshes one icon, if drawn.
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
    /// Reads the editor, not the field, since reading the field ends input method composition.
    func controlTextDidChange(_ notification: Notification) {
        guard let editor = launcherContentView.searchField.currentEditor() else { return }
        launcherContentView.showClearButton(isTextPresent: !editor.string.isEmpty)
        // Wait for the composition to commit; that posts another change.
        guard (editor as? NSTextView)?.hasMarkedText() != true else { return }
        presenter.updateQuery(editor.string)
    }

    /// Handles launcher keys (Tab, arrows, Return, Esc).
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard let command = LauncherKeyCommand(selector) else { return false }
        perform(command)
        return true
    }
}

extension LauncherPanel: NSWindowDelegate {
    /// Losing focus closes the launcher unless it's held open.
    func windowDidResignKey(_ notification: Notification) {
        guard !isHeldOpen else { return }
        presenter.dismiss()
    }
}
