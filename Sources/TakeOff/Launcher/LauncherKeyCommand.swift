import AppKit

/// A key that drives the launcher instead of editing the text. Arrives as an editing command, so an input method
/// that is composing has already had its turn.
enum LauncherKeyCommand: Equatable {
    /// Move by -1 or +1.
    case step(Int)
    /// Open the selected app.
    case openSelected
    /// Close without opening anything.
    case dismiss

    /// Nil for commands the search field handles itself.
    init?(_ selector: Selector) {
        switch selector {
        case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.moveRight(_:)): self = .step(1)
        case #selector(NSResponder.insertBacktab(_:)), #selector(NSResponder.moveLeft(_:)): self = .step(-1)
        case #selector(NSResponder.insertNewline(_:)): self = .openSelected
        case #selector(NSResponder.cancelOperation(_:)): self = .dismiss
        default: return nil
        }
    }
}
