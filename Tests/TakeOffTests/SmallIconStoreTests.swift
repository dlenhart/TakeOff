import AppKit
import Foundation
import Testing
import TakeOffCore
@testable import TakeOff

@MainActor
struct SmallIconStoreTests {
    private static let calculatorPath = "/System/Applications/Calculator.app"

    @Test(.enabled(if: FileManager.default.fileExists(atPath: "/System/Applications/Calculator.app"), "Calculator is not installed"))
    func returnsNilThenTheIconOnceLoaded() async throws {
        let store = SmallIconStore()
        let application = makeLauncherApplication("Calculator", path: Self.calculatorPath)
        #expect(store.icon(for: application) == nil)

        var icon: NSImage?
        for _ in 0..<500 where icon == nil {
            try await Task.sleep(for: .milliseconds(10))
            icon = store.icon(for: application)
        }
        let loadedIcon = try #require(icon)
        #expect(loadedIcon.size == NSSize(width: SmallIconStore.pointLength, height: SmallIconStore.pointLength))
    }

    @Test func aMissingAppGivesNoIconAndIsNotRetriedForever() async throws {
        let store = SmallIconStore()
        let application = makeLauncherApplication("Bogus", path: "/nonexistent/Bogus.app")
        #expect(store.icon(for: application) == nil)

        for _ in 0..<500 where !store.failedIdentities.contains(application.identity) {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.failedIdentities.contains(application.identity))
        #expect(store.icon(for: application) == nil)
    }
}
