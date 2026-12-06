import AppKit

/// Hands focus to an app, then calls `then` once TakeOff is inactive. Returns a cancel function.
typealias FocusHandbackAwaitingDeactivation = @MainActor (NSRunningApplication?, _ then: @escaping @MainActor () -> Void) -> @MainActor () -> Void

/// Gives focus back to the app the user was in before TakeOff took it.
@MainActor
enum FocusHandback {
    /// Reactivates `previousApplication`. Returns false if there's none, it's TakeOff, or macOS refused.
    @discardableResult
    static func handFocusBack(to previousApplication: NSRunningApplication?) -> Bool {
        guard let previousApplication, previousApplication != NSRunningApplication.current else { return false }
        // TODO: a refused activation is not reported to the user; callers that wait for activation proceed at once.
        return previousApplication.activate()
    }

    /// Reactivates the app, then runs `then` once TakeOff itself is inactive.
    ///
    /// Waiting for the other app's activation isn't enough: TakeOff's deactivation arrives ~10 ms later and would
    /// take focus from the launcher. If TakeOff is already inactive or the activation fails, `then` runs at once.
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

/// A notification observer that removes itself after one use.
/// `@unchecked Sendable`: only touched on the main queue.
private final class OneShotObservation: @unchecked Sendable {
    var token: NSObjectProtocol?

    func stop() {
        guard let token else { return }
        NotificationCenter.default.removeObserver(token)
        self.token = nil
    }
}
