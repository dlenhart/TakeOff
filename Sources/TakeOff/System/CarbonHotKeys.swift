import Carbon.HIToolbox

/// Registers shortcuts with Carbon's hot key service, which needs no privacy permission, and reports their presses.
///
/// There is no event tap and no keyboard monitor: macOS delivers only the registered combination to TakeOff.
@MainActor
final class CarbonHotKeys {
    /// 'TRSK': marks TakeOff's registrations in Carbon's shared table.
    private static let signature = OSType(0x5452_534B)

    private var pressHandler: EventHandlerRef?

    /// Called on the main actor for every press of any combination registered here.
    var onPressed: (() -> Void)?

    /// Creates a registrar; the press handler is installed with the first registration.
    init() {}

    isolated deinit {
        guard let pressHandler else { return }
        RemoveEventHandler(pressHandler)
    }

    /// Registers `shortcut` exclusively, so another app that also asks exclusively is refused instead of sharing it.
    ///
    /// Throws `ShortcutError.unavailable` with Carbon's status when the handler or the registration is refused.
    func register(_ shortcut: Shortcut) throws -> EventHotKeyRef {
        try installPressHandlerIfNeeded()
        var registration: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers, EventHotKeyID(signature: Self.signature, id: 1), GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive), &registration)
        guard status == noErr, let registration else { throw ShortcutError.unavailable(status: status) }
        return registration
    }

    /// Removes a registration made by `register`.
    func unregister(_ registration: EventHotKeyRef) {
        // The only failure is an invalid reference, which `register` never returns, so one is a programming error.
        let status = UnregisterEventHotKey(registration)
        precondition(status == noErr, "UnregisterEventHotKey returned \(status)")
    }

    private func installPressHandlerIfNeeded() throws {
        guard pressHandler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Unretained: the handler is removed in deinit, before this object is gone.
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), Self.handlePress, 1, &eventType, context, &pressHandler)
        guard status == noErr else { throw ShortcutError.unavailable(status: status) }
    }

    // Carbon calls this from C, outside Swift's actor checking.
    private nonisolated static let handlePress: EventHandlerUPP = { _, _, context in
        guard let context else { return OSStatus(eventNotHandledErr) }
        let hotKeys = Unmanaged<CarbonHotKeys>.fromOpaque(context).takeUnretainedValue()
        // Hot key events are dispatched by the main event loop, so this is already the main actor's thread.
        MainActor.assumeIsolated { hotKeys.onPressed?() }
        return noErr
    }
}
