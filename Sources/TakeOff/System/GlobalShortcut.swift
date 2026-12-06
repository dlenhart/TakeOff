import Carbon.HIToolbox

/// Keeps exactly one shortcut registered with macOS and passes on its presses.
///
/// Registration goes through injected closures, so the order of registering and unregistering can be tested
/// without touching the system.
@MainActor
final class GlobalShortcut {
    private let register: (Shortcut) throws -> EventHotKeyRef
    private let unregister: (EventHotKeyRef) -> Void
    private var activeRegistration: EventHotKeyRef?

    /// The shortcut macOS currently delivers to TakeOff; nil until one is registered.
    private(set) var activeShortcut: Shortcut?

    /// Called each time the active shortcut is pressed.
    var onPressed: (() -> Void)?

    /// Creates a shortcut holder with nothing registered. `register` throws `ShortcutError.unavailable` on refusal.
    init(register: @escaping (Shortcut) throws -> EventHotKeyRef, unregister: @escaping (EventHotKeyRef) -> Void) {
        self.register = register
        self.unregister = unregister
    }

    /// Makes `shortcut` the active one. Replacing the active shortcut with itself does nothing.
    ///
    /// The new shortcut is registered before the old one is removed, so a refusal leaves the old one working.
    func replace(with shortcut: Shortcut) throws {
        // Registering the active combination again would collide with its own exclusive registration.
        guard shortcut != activeShortcut else { return }
        let newRegistration = try register(shortcut)
        if let activeRegistration { unregister(activeRegistration) }
        activeRegistration = newRegistration
        activeShortcut = shortcut
    }

    /// Passes one press of the active shortcut to `onPressed`; called by the macOS event handler.
    func deliverPress() {
        onPressed?()
    }
}
