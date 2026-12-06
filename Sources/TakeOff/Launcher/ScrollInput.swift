/// Carries out scroll events on the presenter and owns the waiting settle, which exists only while open.
@MainActor
final class ScrollInput {
    private let presenter: LauncherPresenter
    private let settleTimer: SettleTimer
    private var decision = ScrollPhaseDecision()

    /// Creates an input for `presenter`.
    init(presenter: LauncherPresenter, settleTimer: SettleTimer) {
        self.presenter = presenter
        self.settleTimer = settleTimer
    }

    /// Handles one scroll event. The rest of a swipe can arrive after the panel hid, and must start no timer.
    func handle(_ sample: ScrollSample) {
        guard presenter.isOpen else { return }
        for command in decision.commands(for: sample) { perform(command) }
    }

    /// Forgets any gesture in progress and the waiting settle; call when the panel hides.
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
