import Foundation

/// Runs work after the current work finishes, in order.
@MainActor
enum DeferredWork {
    /// Queues `work` on the main run loop. It waits while an alert is open and runs outside any task, which alerts need.
    static func performLater(_ work: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated { work() }
        }
    }
}
