import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Captures the next key combination typed into the settings window while recording.
///
/// Keys arrive through the responder chain of TakeOff's own window, so no keyboard monitor or permission is needed.
struct ShortcutRecorder: NSViewRepresentable {
    /// Whether the next key combination is captured.
    let isRecording: Bool
    /// Receives the key code and Carbon modifier bits of the captured combination.
    let onRecord: (_ keyCode: UInt32, _ modifiers: UInt32) -> Void
    /// Called when recording stops without a combination: Esc, or focus moved elsewhere.
    let onCancel: () -> Void

    /// Creates the invisible view that receives the keys.
    func makeNSView(context: Context) -> ShortcutRecorderView {
        ShortcutRecorderView()
    }

    /// Passes the current state and callbacks to the view.
    func updateNSView(_ view: ShortcutRecorderView, context: Context) {
        view.onRecord = onRecord
        view.onCancel = onCancel
        view.isRecording = isRecording
    }
}

/// Becomes first responder while recording and turns the next key press into a key code and Carbon modifiers.
final class ShortcutRecorderView: NSView {
    /// Receives the key code and Carbon modifier bits of the captured combination.
    var onRecord: ((_ keyCode: UInt32, _ modifiers: UInt32) -> Void)?
    /// Called when recording stops without a combination.
    var onCancel: (() -> Void)?

    /// Whether the next key press is captured; turning it on takes keyboard focus.
    var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            updateFocus()
        }
    }

    /// Only a recording view takes focus, so the window's normal keyboard navigation is untouched otherwise.
    override var acceptsFirstResponder: Bool { isRecording }

    /// The Carbon modifier bits for AppKit's modifier flags.
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        return UInt32(modifiers)
    }

    /// Takes focus when recording started before the view was in a window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateFocus()
    }

    /// Captures a plain key press while recording.
    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        capture(event)
    }

    /// Captures Command combinations, which AppKit offers as key equivalents before `keyDown`.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, window?.firstResponder === self else { return super.performKeyEquivalent(with: event) }
        capture(event)
        return true
    }

    /// Losing focus while recording, as by clicking elsewhere, cancels the recording.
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
