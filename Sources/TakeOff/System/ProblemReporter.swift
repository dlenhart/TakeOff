import Foundation

/// The kinds of failure the user can be told about. Each kind holds at most one message at a time.
///
/// The declaration order is the order the menu bar lists them in.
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

/// Remembers the current message of each problem kind and shows alerts for the urgent ones.
///
/// Remembered messages feed the menu bar's problem list; an alert interrupts the user once, when reported.
@MainActor
final class ProblemReporter {
    private let presentAlert: @MainActor (String) -> Void
    private let bringAlertForward: @MainActor () -> Bool

    /// The unresolved problems and their latest messages.
    private(set) var messages: [Problem: String] = [:] {
        didSet { onMessagesChange?() }
    }

    /// Called after `messages` changed, so the menu bar can show or clear its warning.
    var onMessagesChange: (() -> Void)?

    /// The current messages in `Problem` declaration order.
    var orderedMessages: [String] { Problem.allCases.compactMap { messages[$0] } }

    /// Creates a reporter that shows alerts through `presentAlert`.
    ///
    /// `bringOpenAlertForward` brings an alert that is on screen to the front and tells whether there was one;
    /// the default, for tests that never show one, says there is none.
    init(presentAlert: @escaping @MainActor (String) -> Void, bringOpenAlertForward: @escaping @MainActor () -> Bool = { false }) {
        self.presentAlert = presentAlert
        bringAlertForward = bringOpenAlertForward
    }

    /// Stores `message` as the current one for `problem`, replacing the previous one, and shows an alert only when `isAlert`.
    func report(_ problem: Problem, message: String, isAlert: Bool) {
        messages[problem] = message
        if isAlert { presentAlert(message) }
    }

    /// Forgets the message for `problem`; resolving a problem that is not reported does nothing.
    func resolve(_ problem: Problem) {
        guard messages[problem] != nil else { return }
        messages[problem] = nil
    }

    /// Brings an alert that is on screen to the front; returns whether there was one, so the caller does nothing else.
    ///
    /// While an alert is open the user must answer it first, so a shortcut press or menu bar click shows it again.
    func bringOpenAlertForward() -> Bool {
        bringAlertForward()
    }
}
