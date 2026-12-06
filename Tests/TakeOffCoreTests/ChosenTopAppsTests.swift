import Testing
import TakeOffCore

struct ChosenTopAppsTests {
    @Test func resolveKeepsStoredOrderOfInstalledPicks() {
        let apps = ["A", "B", "C"].map { makeApplication($0) }
        let stored = [apps[2], apps[0]].map(\.identity)
        #expect(ChosenTopApps.resolve(stored, in: apps) == stored)
    }

    @Test func resolveDropsPicksThatAreNotInstalled() {
        let apps = [makeApplication("A")]
        let gone = makeApplication("Gone").identity
        #expect(ChosenTopApps.resolve([gone, apps[0].identity], in: apps) == [apps[0].identity])
    }

    @Test func resolveFollowsAMovedAppByBundleIdentifier() {
        let moved = makeApplication("A", bundleIdentifier: "id.a", path: "/New/A.app")
        let stored = ApplicationIdentity(bundleIdentifier: "id.a", path: "/Old/A.app")
        #expect(ChosenTopApps.resolve([stored], in: [moved]) == [moved.identity])
    }

    @Test func resolveIgnoresAnAmbiguousBundleIdentifier() {
        let first = makeApplication("A", bundleIdentifier: "id.a", path: "/One/A.app")
        let second = makeApplication("A", bundleIdentifier: "id.a", path: "/Two/A.app")
        let stored = ApplicationIdentity(bundleIdentifier: "id.a", path: "/Old/A.app")
        #expect(ChosenTopApps.resolve([stored], in: [first, second]).isEmpty)
    }

    @Test func resolveRemovesDuplicates() {
        let app = makeApplication("A", bundleIdentifier: "id.a", path: "/New/A.app")
        let moved = ApplicationIdentity(bundleIdentifier: "id.a", path: "/Old/A.app")
        #expect(ChosenTopApps.resolve([app.identity, moved], in: [app]) == [app.identity])
    }

    @Test func resolveKeepsAtMostTen() {
        let apps = (0..<12).map { makeApplication("App\($0)") }
        let stored = apps.map(\.identity)
        #expect(ChosenTopApps.resolve(stored, in: apps) == Array(stored.prefix(10)))
    }
}
