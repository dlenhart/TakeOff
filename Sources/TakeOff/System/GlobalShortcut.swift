import Carbon.HIToolbox

/// Keeps exactly one shortcut registered and passes on its presses. Registration is injected for testing.
@MainActor
final class GlobalShortcut {
    private let register: (Shortcut) throws -> EventHotKeyRef
    private let unregister: (EventHotKeyRef) -> Void
    private var activeRegistration: EventHotKeyRef?

    /// The registered shortcut, if any.
    private(set) var activeShortcut: Shortcut?

    /// Called on each press.
    var onPressed: (() -> Void)?

    /// Starts with nothing registered.
    init(register: @escaping (Shortcut) throws -> EventHotKeyRef, unregister: @escaping (EventHotKeyRef) -> Void) {
        self.register = register
        self.unregister = unregister
    }

    /// Switches to `shortcut`, registering it before dropping the old one so a refusal keeps the old one working.
    func replace(with shortcut: Shortcut) throws {
        // Re-registering would collide with its own exclusive registration.
        guard shortcut != activeShortcut else { return }
        let newRegistration = try register(shortcut)
        if let activeRegistration { unregister(activeRegistration) }
        activeRegistration = newRegistration
        activeShortcut = shortcut
    }

    /// Called by the event handler on a press.
    func deliverPress() {
        onPressed?()
    }
}
