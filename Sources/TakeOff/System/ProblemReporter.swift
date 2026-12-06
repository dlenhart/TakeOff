import Foundation

/// Kinds of problem, one message each. Listed in the menu in this order.
enum Problem: Hashable, CaseIterable {
    case shortcut
    case topApps
    case catalog
    case skippedLocations
    case malformedBundles
    case folderNotifications
    case history
    case launch
    case internalFault
}

/// Keeps the current message for each problem (shown in the menu) and alerts for urgent ones.
@MainActor
final class ProblemReporter {
    private let presentAlert: @MainActor (String) -> Void
    private let bringAlertForward: @MainActor () -> Bool

    /// Unresolved problems and their messages.
    private(set) var messages: [Problem: String] = [:] {
        didSet { onMessagesChange?() }
    }

    /// Called when `messages` changes.
    var onMessagesChange: (() -> Void)?

    /// Messages in menu order.
    var orderedMessages: [String] { Problem.allCases.compactMap { messages[$0] } }

    /// `bringOpenAlertForward` surfaces an open alert and says if there was one; the default is for tests.
    init(presentAlert: @escaping @MainActor (String) -> Void, bringOpenAlertForward: @escaping @MainActor () -> Bool = { false }) {
        self.presentAlert = presentAlert
        bringAlertForward = bringOpenAlertForward
    }

    /// Sets the message for `problem`, alerting if `isAlert`.
    func report(_ problem: Problem, message: String, isAlert: Bool) {
        messages[problem] = message
        if isAlert { presentAlert(message) }
    }

    /// Clears `problem`.
    func resolve(_ problem: Problem) {
        guard messages[problem] != nil else { return }
        messages[problem] = nil
    }

    /// Surfaces an open alert; returns true if there was one, so the caller stops there.
    func bringOpenAlertForward() -> Bool {
        bringAlertForward()
    }
}
