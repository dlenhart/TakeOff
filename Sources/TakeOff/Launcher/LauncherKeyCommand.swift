import AppKit

/// A key that drives the launcher instead of editing the search text.
///
/// Keys arrive as text editing commands, so an input method that is composing text has already had its turn.
enum LauncherKeyCommand: Equatable {
    /// Move the selection by -1 or +1.
    case step(Int)
    /// Open the selected application.
    case openSelected
    /// Close the launcher without opening anything.
    case dismiss

    /// Nil for a command that belongs to the search field.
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
