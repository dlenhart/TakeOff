/// Feeds scroll events to the presenter and owns the pending snap.
@MainActor
final class ScrollInput {
    private let presenter: LauncherPresenter
    private let settleTimer: SettleTimer
    private var decision = ScrollPhaseDecision()

    /// Creates the input.
    init(presenter: LauncherPresenter, settleTimer: SettleTimer) {
        self.presenter = presenter
        self.settleTimer = settleTimer
    }

    /// Handles one event. Ignored once the panel is closed, so a trailing swipe starts no timer.
    func handle(_ sample: ScrollSample) {
        guard presenter.isOpen else { return }
        for command in decision.commands(for: sample) { perform(command) }
    }

    /// Forgets the gesture and the pending snap; call when the panel hides.
    func reset() {
        settleTimer.cancel()
        decision = ScrollPhaseDecision()
    }

    private func perform(_ command: ScrollCommand) {
        switch command {
        case .gestureBegan: presenter.gestureBegan()
        case .scrolled(let points): presenter.scrolled(byPoints: points)
        case .momentumScrolled(let points): presenter.momentumScrolled(byPoints: points)
        case .settle: presenter.settle()
        case .settleLater(let seconds):
            settleTimer.schedule(afterSeconds: seconds) { [weak presenter] in presenter?.settle() }
        case .cancelWaitingSettle: settleTimer.cancel()
        }
    }
}
