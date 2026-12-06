import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Captures the next key combination in the Settings window, through the normal responder chain (no permission).
struct ShortcutRecorder: NSViewRepresentable {
    /// Whether to capture the next combination.
    let isRecording: Bool
    /// Gets the key code and Carbon modifiers.
    let onRecord: (_ keyCode: UInt32, _ modifiers: UInt32) -> Void
    /// Called on Esc or when focus moves away.
    let onCancel: () -> Void

    /// Makes the invisible key-catching view.
    func makeNSView(context: Context) -> ShortcutRecorderView {
        ShortcutRecorderView()
    }

    /// Passes state and callbacks on.
    func updateNSView(_ view: ShortcutRecorderView, context: Context) {
        view.onRecord = onRecord
        view.onCancel = onCancel
        view.isRecording = isRecording
    }
}

/// Takes focus while recording and reports the next key press.
final class ShortcutRecorderView: NSView {
    /// Gets the key code and Carbon modifiers.
    var onRecord: ((_ keyCode: UInt32, _ modifiers: UInt32) -> Void)?
    /// Called when recording is cancelled.
    var onCancel: (() -> Void)?

    /// Turning it on takes focus.
    var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            updateFocus()
        }
    }

    /// Only while recording, so normal keyboard navigation is unaffected.
    override var acceptsFirstResponder: Bool { isRecording }

    /// Converts AppKit modifier flags to Carbon bits.
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        return UInt32(modifiers)
    }

    /// Takes focus if recording started before the view had a window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateFocus()
    }

    /// Captures a plain key press.
    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        capture(event)
    }

    /// Captures Command combos, which arrive as key equivalents.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        capture(event)
        return true
    }

    /// Clicking elsewhere cancels recording.
    override func resignFirstResponder() -> Bool {
        if isRecording { onCancel?() }
        return super.resignFirstResponder()
    }

    private func updateFocus() {
        guard let window else { return }
        if isRecording {
            window.makeFirstResponder(self)
            return
        }
        guard window.firstResponder === self else { return }
        window.makeFirstResponder(nil)
    }

    private func capture(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        let modifiers = Self.carbonModifiers(from: event.modifierFlags)
        if Int(event.keyCode) == kVK_Escape, modifiers == 0 {
            onCancel?()
            return
        }
        onRecord?(UInt32(event.keyCode), modifiers)
    }
}
