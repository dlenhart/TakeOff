import Carbon.HIToolbox

/// Registers shortcuts with Carbon's hot key service and reports presses. macOS delivers only the registered combo,
/// so no keyboard monitor or permission is needed.
@MainActor
final class CarbonHotKeys {
    /// 'TRSK', tagging TakeOff's registrations.
    private static let signature = OSType(0x5452_534B)

    private var pressHandler: EventHandlerRef?

    /// Called for every press of a registered shortcut.
    var onPressed: (() -> Void)?

    /// The press handler is installed on first registration.
    init() {}

    isolated deinit {
        guard let pressHandler else { return }
        RemoveEventHandler(pressHandler)
    }

    /// Registers `shortcut` exclusively. Throws `ShortcutError.unavailable` if Carbon refuses.
    func register(_ shortcut: Shortcut) throws -> EventHotKeyRef {
        try installPressHandlerIfNeeded()
        var registration: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers, EventHotKeyID(signature: Self.signature, id: 1), GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive), &registration)
        guard status == noErr, let registration else { throw ShortcutError.unavailable(status: status) }
        return registration
    }

    /// Removes a registration.
    func unregister(_ registration: EventHotKeyRef) {
        // Can only fail for an invalid ref, which `register` never returns.
        let status = UnregisterEventHotKey(registration)
        precondition(status == noErr, "UnregisterEventHotKey returned \(status)")
    }

    private func installPressHandlerIfNeeded() throws {
        guard pressHandler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Unretained: deinit removes the handler first.
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), Self.handlePress, 1, &eventType, context, &pressHandler)
        guard status == noErr else { throw ShortcutError.unavailable(status: status) }
    }

    // Called from C by Carbon.
    private nonisolated static let handlePress: EventHandlerUPP = { _, _, context in
        guard let context else { return OSStatus(eventNotHandledErr) }
        let hotKeys = Unmanaged<CarbonHotKeys>.fromOpaque(context).takeUnretainedValue()
        // Hot key events arrive on the main thread.
        MainActor.assumeIsolated { hotKeys.onPressed?() }
        return noErr
    }
}
