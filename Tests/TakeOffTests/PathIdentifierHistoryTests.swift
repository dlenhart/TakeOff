import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

/// History for apps without a bundle identifier (ADR 0004), whose identifier is `path:` plus the path.
@MainActor
struct PathIdentifierHistoryTests {
    private let november30th2026 = LaunchDay(daysSinceEpoch: 20_787)

    private func pathApplication(_ path: String) -> ApplicationIdentity {
        ApplicationIdentity(bundleIdentifier: "path:" + path, path: path)
    }

    @Test func historyOfAnAppWithAPathIdentifierRoundTripsWithItsCounts() throws {
        let tree = try TemporaryDirectory()
        defer { tree.remove() }
        let game = pathApplication("/Users/test/Applications/Game.app")
        var history = LaunchHistory()
        try history.add(7, for: game, on: november30th2026)
        let repository = JsonLaunchHistoryRepository(directory: tree.url, dateProvider: FixedDateProvider.november30th2026)
        try repository.save(history)

        let loaded = try repository.load()
        #expect(loaded == history)
        #expect(loaded.counts(for: game) == [november30th2026: 7])
    }

    @Test func reconciliationNeverMovesHistoryBetweenTwoAppsWithPathIdentifiers() throws {
        let old = pathApplication("/Applications/Old.app")
        let new = pathApplication("/Applications/New.app")
        var history = LaunchHistory()
        try history.add(5, for: old, on: november30th2026)

        let installed = [InstalledApplication(identity: new, name: "New")]
        let reconciled = history.reconciled(with: installed)
        #expect(reconciled.counts(for: old) == [november30th2026: 5])
        #expect(reconciled.counts(for: new).isEmpty)
    }
}
