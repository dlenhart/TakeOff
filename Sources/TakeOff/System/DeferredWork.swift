import Foundation

/// Runs work after whatever is running now, in the order it was queued.
@MainActor
enum DeferredWork {
    /// Queues `work` in the main run loop's default mode.
    ///
    /// Blocks run in the order they were queued, and none runs while a modal alert is open, so work queued after
    /// an alert starts only once that alert is closed. It also runs outside any task, which an alert needs.
    static func performLater(_ work: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated { work() }
        }
    }
}
