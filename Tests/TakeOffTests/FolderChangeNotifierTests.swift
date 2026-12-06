import Foundation
import Testing
@testable import TakeOff

@MainActor
struct FolderChangeNotifierTests {
    private final class Token {}

    /// Starts a notifier whose callback holds a token, lets the notifier go, and returns a weak view of the token.
    private func startAndDrop(root: URL) throws -> WeakToken {
        let token = Token()
        let notifier = FolderChangeNotifier(roots: [root], latency: 0.1)
        try notifier.start(onChange: { _ = token })
        return WeakToken(token: token)
    }

    private struct WeakToken {
        weak var token: Token?
    }

    /// The only test that uses real file system events; every wait is bounded.
    @Test func reportsAChangeOnTheMainThread() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let root = try tree.makeFolder("Root")
        let changes = Mailbox<Bool>()
        let notifier = FolderChangeNotifier(roots: [root], latency: 0.1)
        try notifier.start(onChange: { changes.send(Thread.isMainThread) })

        // The system may still deliver an event for the root's own creation; let those pass first, so only
        // the change below can satisfy the wait.
        while await changes.next(timeout: .milliseconds(600)) != nil {}

        try tree.makeApplication("Root/New.app")
        #expect(await changes.next(timeout: .seconds(10)) == true)
        withExtendedLifetime(notifier) {}
    }

    @Test func releasesItsStreamAndCallbackWhenDeallocated() async throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let root = try tree.makeFolder("Root")
        let weakToken = try startAndDrop(root: root)
        // Stopping and releasing the stream lets go of the callback, and with it the token; the system may
        // take a moment to do so, so wait a bounded while.
        var remainingChecks = 300
        while weakToken.token != nil, remainingChecks > 0 {
            remainingChecks -= 1
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(weakToken.token == nil)
    }
}
