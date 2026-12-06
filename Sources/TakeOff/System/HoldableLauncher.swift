import AppKit

/// The launcher, as the coordinator sees it.
@MainActor
protocol HoldableLauncher: AnyObject {
    /// Whether the launcher is open.
    var isOpen: Bool { get }
    /// While true, losing focus doesn't dismiss it.
    var isHeldOpen: Bool { get set }
    /// Puts focus back in the search field.
    func takeTypingAgain()
}
