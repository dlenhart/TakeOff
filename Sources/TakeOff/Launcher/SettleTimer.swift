import Foundation

/// Runs one action after a delay; scheduling again replaces it.
@MainActor
final class SettleTimer {
    private let start: (_ seconds: Double, _ action: @escaping @MainActor () -> Void) -> (() -> Void)
    private var cancelWaiting: (() -> Void)?

    /// `start` runs the action after the delay and returns a cancel function.
    init(start: @escaping (_ seconds: Double, _ action: @escaping @MainActor () -> Void) -> (() -> Void)) {
        self.start = start
    }

    /// A main run loop timer that also fires during mouse or menu tracking.
    convenience init() {
        self.init { seconds, action in
            let timer = Timer(timeInterval: seconds, repeats: false) { _ in
                MainActor.assumeIsolated { action() }
            }
            RunLoop.main.add(timer, forMode: .common)
            return { timer.invalidate() }
        }
    }

    /// Runs `action` after `seconds`, replacing any pending one.
    func schedule(afterSeconds seconds: Double, action: @escaping @MainActor () -> Void) {
        cancel()
        cancelWaiting = start(seconds) { [weak self] in
            self?.cancelWaiting = nil
            action()
        }
    }

    /// Cancels the pending action.
    func cancel() {
        cancelWaiting?()
        cancelWaiting = nil
    }
}
