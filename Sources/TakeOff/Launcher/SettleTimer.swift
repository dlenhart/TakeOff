import Foundation

/// Runs one action after a delay; scheduling again replaces the waiting action.
@MainActor
final class SettleTimer {
    private let start: (_ seconds: Double, _ action: @escaping @MainActor () -> Void) -> (() -> Void)
    private var cancelWaiting: (() -> Void)?

    /// Creates a timer; `start` runs the action once after the delay and returns a function that cancels it.
    init(start: @escaping (_ seconds: Double, _ action: @escaping @MainActor () -> Void) -> (() -> Void)) {
        self.start = start
    }

    /// Creates a timer on the main run loop that also fires while a mouse button or menu is being tracked.
    convenience init() {
        self.init { seconds, action in
            let timer = Timer(timeInterval: seconds, repeats: false) { _ in
                MainActor.assumeIsolated { action() }
            }
            RunLoop.main.add(timer, forMode: .common)
            return { timer.invalidate() }
        }
    }

    /// Runs `action` after `seconds`, instead of any action still waiting.
    func schedule(afterSeconds seconds: Double, action: @escaping @MainActor () -> Void) {
        cancel()
        cancelWaiting = start(seconds) { [weak self] in
            self?.cancelWaiting = nil
            action()
        }
    }

    /// Drops the waiting action, if any.
    func cancel() {
        cancelWaiting?()
        cancelWaiting = nil
    }
}
