import Foundation
import Testing
import TakeOffCore

struct LaunchHistoryTests {
    private let app = makeApplication("App").identity
    private let day = LaunchDay(daysSinceEpoch: 100)

    private func history(_ entries: [(ApplicationIdentity, Int, Int)]) -> LaunchHistory {
        var result = LaunchHistory()
        for (identity, dayNumber, count) in entries {
            try! result.add(count, for: identity, on: LaunchDay(daysSinceEpoch: dayNumber))
        }
        return result
    }

    @Test func nonPositiveCountThrowsAndLeavesHistoryUnchanged() throws {
        var subject = history([(app, 100, 2)])
        let original = subject
        #expect(throws: LaunchHistoryError.nonPositiveCount) { try subject.add(0, for: app, on: day) }
        #expect(throws: LaunchHistoryError.nonPositiveCount) { try subject.add(-1, for: app, on: day) }
        #expect(subject == original)
        var empty = LaunchHistory()
        #expect(throws: LaunchHistoryError.nonPositiveCount) { try empty.add(0, for: app, on: day) }
        #expect(empty.identities.isEmpty)
    }

    @Test func overflowThrowsAndLeavesStoredCountUnchanged() throws {
        var subject = LaunchHistory()
        try subject.add(Int.max, for: app, on: day)
        #expect(throws: LaunchHistoryError.countOverflow) { try subject.add(1, for: app, on: day) }
        #expect(subject.counts(for: app) == [day: Int.max])
    }

    @Test func addAccumulatesOntoExistingDay() throws {
        var subject = LaunchHistory()
        try subject.add(2, for: app, on: day)
        try subject.add(3, for: app, on: day)
        #expect(subject.counts(for: app) == [day: 5])
    }

    @Test func launchDayFloorsToUTCDaysBeforeEpoch() {
        #expect(LaunchDay(date: Date(timeIntervalSince1970: -1)).daysSinceEpoch == -1)
        #expect(LaunchDay(date: Date(timeIntervalSince1970: -86_400)).daysSinceEpoch == -1)
        #expect(LaunchDay(date: Date(timeIntervalSince1970: 86_399)).daysSinceEpoch == 0)
        #expect(LaunchDay(date: Date(timeIntervalSince1970: 86_400)).daysSinceEpoch == 1)
    }

    @Test func prunedDropsStrictlyEarlierDaysAndEmptiedIdentities() {
        let other = makeApplication("Other").identity
        let result = history([(app, 9, 1), (app, 10, 2), (other, 5, 1)]).pruned(before: LaunchDay(daysSinceEpoch: 10))
        #expect(result.counts(for: app) == [LaunchDay(daysSinceEpoch: 10): 2])
        #expect(result.identities == [app])
    }

    @Test func soleCandidateInheritsHistory() {
        let old = ApplicationIdentity(bundleIdentifier: "com.x", path: "/old/X.app")
        let moved = ApplicationIdentity(bundleIdentifier: "com.x", path: "/new/X.app")
        let original = history([(old, 1, 3), (old, 2, 4)])
        let oldCounts = original.counts(for: old)
        let result = original.reconciled(with: [InstalledApplication(identity: moved, name: "X")])
        #expect(result.counts(for: moved) == oldCounts)
        #expect(result.counts(for: old).isEmpty)
    }

    @Test func ambiguousCandidatesKeepHistoryUnchanged() {
        let old = ApplicationIdentity(bundleIdentifier: "com.x", path: "/old/X.app")
        let first = ApplicationIdentity(bundleIdentifier: "com.x", path: "/a/X.app")
        let second = ApplicationIdentity(bundleIdentifier: "com.x", path: "/b/X.app")
        let original = history([(old, 1, 3)])
        let installed = [first, second].map { InstalledApplication(identity: $0, name: "X") }
        #expect(original.reconciled(with: installed) == original)
    }

    @Test func candidateWithOwnHistoryKeepsHistoryUnchanged() {
        let old = ApplicationIdentity(bundleIdentifier: "com.x", path: "/old/X.app")
        let moved = ApplicationIdentity(bundleIdentifier: "com.x", path: "/new/X.app")
        let original = history([(old, 1, 3), (moved, 1, 1)])
        #expect(original.reconciled(with: [InstalledApplication(identity: moved, name: "X")]) == original)
    }

    @Test func twoMissingIdentitiesWithSameBundleIdentifierAreNotInherited() {
        let oldOne = ApplicationIdentity(bundleIdentifier: "com.x", path: "/one/X.app")
        let oldTwo = ApplicationIdentity(bundleIdentifier: "com.x", path: "/two/X.app")
        let moved = ApplicationIdentity(bundleIdentifier: "com.x", path: "/new/X.app")
        let original = history([(oldOne, 1, 3), (oldTwo, 1, 5)])
        #expect(original.reconciled(with: [InstalledApplication(identity: moved, name: "X")]) == original)
    }

    @Test func installedIdentityKeepsItsHistory() {
        let original = history([(app, 1, 3)])
        #expect(original.reconciled(with: [makeApplication("App")]) == original)
    }
}
